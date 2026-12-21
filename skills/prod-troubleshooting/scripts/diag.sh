#!/usr/bin/env bash
# diag.sh —— 线上排查现场只读采集脚本（prod-troubleshooting 技能内置）
#
# 定位：安装/下载受限的 CentOS 主机上，一条命令完成「主机状态 + JVM 状态」只读采集，
#       自动产出 report.md 并打包诊断包，保存现场。
# 只读原则：除输出目录与最终 tar.gz 外不写任何文件；不安装软件、不改配置、不重启、不清理。
# 兼容：CentOS 7/8/9（bash >= 4.2），不依赖 Python；Windows 开发机不能直接运行。
# 退出码：0 采集完成（允许存在 skipped 项）；1 参数错误或初始化失败。

set -u
export LC_ALL=C
umask 077
exec 9>&1   # 保存调用方原本的 stdout，供中断提示使用（避免被块重定向吞掉）

SCRIPT_VERSION="1.0.0"

# ---- 阈值常量（只作「需关注」提示，不是根因结论；可按环境基线调整） ----
LOAD_RATIO_WARN=1.0        # load1 > 核数 × 1.0
MEM_AVAIL_PCT_WARN=10      # MemAvailable 占比 < 10%
IO_UTIL_WARN=80            # iostat %util >= 80
IO_AWAIT_WARN=20           # iostat await >= 20 ms
DISK_USE_WARN=85           # 磁盘 Use% >= 85
INODE_USE_WARN=85          # inode IUse% >= 85
CLOSE_WAIT_WARN=50         # CLOSE_WAIT 连接数 >= 50
BLOCKED_WARN=20            # jstack 中 BLOCKED 线程数 >= 20

SAMPLE_SECONDS=5
OUT_ROOT="."
NO_JVM=0
DUMP_PID=""
JVM_STATUS="skipped"
TARBALL=""

usage() {
  cat <<'EOF'
diag.sh —— 线上排查现场只读采集（主机 + JVM + 自动报告）

用法:
  bash diag.sh [选项]

选项:
  --seconds N           采样窗口秒数（1~60，默认 5）
  --out DIR             输出根目录（默认当前目录）
  --no-jvm              跳过 JVM 采集
  --with-heap-dump PID  仅对指定 PID 执行堆转储（显式门控：STW 风险、磁盘 >= 2×RSS、timeout 180）
  --help                显示本帮助

输出:
  <out>/diag-<hostname>-<YYYYMMDD-HHMMSS>/report.md   自动报告（中文，六节）
  <out>/diag-<hostname>-<YYYYMMDD-HHMMSS>/raw/        原始命令输出与 _skipped.txt
  <out>/diag-<hostname>-<YYYYMMDD-HHMMSS>.tar.gz      诊断包
  退出码: 0 采集完成（允许存在 skipped 项）；1 参数错误或初始化失败

已知限制:
  - 容器内 JVM 不采集（宿主机 jps 不可见，进容器执行或使用 Arthas）
  - 不采中间件状态（MySQL/Redis/MQ）与应用日志全文
  - JDK 工具与目标 JVM 版本不一致时 jstat/jstack 可能失败（记 skipped）
  - 以 CentOS 7/8/9 为优先验证目标，其他发行版未验证
  - Windows 开发机不能直接运行；堆转储文件 heap-<PID>.hprof 不打入 tar 包
  - 堆转储命令执行前会打印 STW 告警，默认关闭，必须显式传入 --with-heap-dump PID
EOF
}

die() {
  echo "错误: $*" >&2
  echo "" >&2
  usage >&2
  exit 1
}

# ---- 参数解析 ----
while [ $# -gt 0 ]; do
  case "$1" in
    --seconds)
      [ $# -ge 2 ] || die "--seconds 需要参数"
      SAMPLE_SECONDS="$2"; shift 2 ;;
    --seconds=*)
      SAMPLE_SECONDS="${1#*=}"; shift ;;
    --out)
      [ $# -ge 2 ] || die "--out 需要参数"
      OUT_ROOT="$2"; shift 2 ;;
    --out=*)
      OUT_ROOT="${1#*=}"; shift ;;
    --no-jvm)
      NO_JVM=1; shift ;;
    --with-heap-dump)
      [ $# -ge 2 ] || die "--with-heap-dump 需要 PID"
      DUMP_PID="$2"; shift 2 ;;
    --with-heap-dump=*)
      DUMP_PID="${1#*=}"; shift ;;
    --help|-h)
      usage; exit 0 ;;
    *)
      echo "错误: 未知参数: $1" >&2
      echo "" >&2
      usage >&2
      exit 1 ;;
  esac
done

case "$SAMPLE_SECONDS" in
  ''|*[!0-9]*) die "--seconds 必须是 1~60 的整数（当前: $SAMPLE_SECONDS）" ;;
esac
if [ "$SAMPLE_SECONDS" -lt 1 ] || [ "$SAMPLE_SECONDS" -gt 60 ]; then
  die "--seconds 超出范围（1~60，当前: $SAMPLE_SECONDS）"
fi
if [ -n "$DUMP_PID" ]; then
  case "$DUMP_PID" in
    ''|*[!0-9]*) die "--with-heap-dump 的 PID 必须是数字（当前: $DUMP_PID）" ;;
  esac
  if [ "$NO_JVM" -eq 1 ]; then
    die "--no-jvm 与 --with-heap-dump 不能同时使用"
  fi
fi

# ---- 输出目录初始化 ----
HOST_RAW="$(hostname 2>/dev/null || echo unknown)"
HOST="$(printf '%s' "$HOST_RAW" | tr -c 'A-Za-z0-9._-' '-')"
[ -n "$HOST" ] || HOST="unknown"
TS="$(date +%Y%m%d-%H%M%S 2>/dev/null || echo 00000000-000000)"
START_EPOCH="$(date +%s 2>/dev/null || echo 0)"
BASE="diag-${HOST}-${TS}"
OUT="$OUT_ROOT/$BASE"
RAW="$OUT/raw"
SKIPPED_FILE="$RAW/_skipped.txt"

if ! mkdir -p "$RAW" 2>/dev/null; then
  echo "错误: 无法创建输出目录: $RAW" >&2
  exit 1
fi
: > "$SKIPPED_FILE"

on_interrupt() {
  # 此时可能处于某个 { ... } > raw 重定向块内，提示必须写到保存的 fd 9（原有 stdout）
  echo "" >&9
  echo "已中断。已采集的部分保留在: $OUT" >&9
  exit 130
}
trap on_interrupt INT TERM

# ---- 通用小工具 ----
have() { command -v "$1" >/dev/null 2>&1; }

# GNU timeout 默认把子命令放入独立进程组，终端的 Ctrl-C 组信号到不了子进程，
# 会拖到当前命令自然结束才执行 trap。支持 --foreground 时启用，让组信号直达子进程。
TIMEOUT_FG=""
if have timeout && timeout --foreground 1 true >/dev/null 2>&1; then
  TIMEOUT_FG="--foreground"
fi

skip() { # skip <项目> <原因>
  printf '%s|%s\n' "$1" "$2" >> "$SKIPPED_FILE"
}

limit() { # limit <秒> <命令...>
  local t="$1"; shift
  if have timeout; then
    timeout ${TIMEOUT_FG:-} "$t" "$@"
  else
    "$@"
  fi
}

run_cap() { # run_cap <超时秒> <输出文件名> <标签> <命令...>
  local tout="$1" out="$2" label="$3"; shift 3
  if ! have "$1"; then
    skip "$label" "命令不存在: $1"
    return 1
  fi
  limit "$tout" "$@" > "$RAW/$out" 2>&1
  local rc=$?
  if [ "$rc" -ne 0 ]; then
    skip "$label" "执行失败或超时 (rc=$rc)"
    return 1
  fi
  return 0
}

# ---- 采集：主机 ----
collect_basic() {
  {
    echo "== date";       date '+%F %T %z' 2>&1
    echo; echo "== hostname";  hostname 2>&1
    echo; echo "== id";        id 2>&1
    echo; echo "== uname";     uname -a 2>&1
    echo; echo "== os-release"
    if [ -r /etc/os-release ]; then
      cat /etc/os-release 2>&1
    elif [ -r /etc/centos-release ]; then
      cat /etc/centos-release 2>&1
    else
      echo "(无 /etc/os-release 与 /etc/centos-release)"
    fi
    echo; echo "== nproc"
    nproc 2>&1 || getconf _NPROCESSORS_ONLN 2>&1
    echo; echo "== uptime";    uptime 2>&1
    echo; echo "== uptime -s"; uptime -s 2>&1
    echo; echo "== loadavg";   cat /proc/loadavg 2>&1
  } > "$RAW/01-basic.txt" 2>&1
}

collect_tools() {
  : > "$RAW/00-tools.txt"
  local c
  for c in sos perf asprof jps jstat jstack jcmd jmap mpstat iostat pidstat sar; do
    if have "$c"; then
      echo "$c=yes" >> "$RAW/00-tools.txt"
    else
      echo "$c=no" >> "$RAW/00-tools.txt"
    fi
  done
}

collect_cpu() {
  if have top; then
    {
      limit 20 top -b -n 1 2>&1 | head -n 80
      echo "... (已截断至前 80 行；完整内容可手工执行 top -b -n 1)"
    } > "$RAW/03-top.txt" 2>&1
  else
    skip "top" "命令不存在: top"
  fi

  if have mpstat; then
    run_cap $((SAMPLE_SECONDS + 15)) "03-mpstat.txt" "mpstat" mpstat -P ALL 1 "$SAMPLE_SECONDS"
  else
    skip "mpstat" "命令不存在: mpstat（sysstat 未安装）"
  fi

  if have pidstat; then
    {
      limit $((SAMPLE_SECONDS + 15)) pidstat -u 1 "$SAMPLE_SECONDS" 2>&1 | head -n 200
      echo "... (已截断至前 200 行；完整内容可手工执行 pidstat -u 1 N)"
    } > "$RAW/03-pidstat.txt" 2>&1
  else
    skip "pidstat" "命令不存在: pidstat（sysstat 未安装）"
  fi
}

collect_memory() {
  if have free; then
    run_cap 10 "02-free.txt" "free" free -m
  else
    skip "free" "命令不存在: free"
  fi

  if have vmstat; then
    run_cap $((SAMPLE_SECONDS + 15)) "02-vmstat.txt" "vmstat" vmstat 1 "$SAMPLE_SECONDS"
  else
    skip "vmstat" "命令不存在: vmstat"
  fi

  if have dmesg; then
    local dmesg_tmp="$OUT/.dmesg.tmp" dmesg_err="$OUT/.dmesg.err"
    dmesg -T > "$dmesg_tmp" 2>"$dmesg_err"
    local rc=$?
    if [ "$rc" -ne 0 ]; then
      # 老版本 dmesg 可能不支持 -T，回退普通 dmesg
      dmesg > "$dmesg_tmp" 2>>"$dmesg_err"
      rc=$?
    fi
    if [ "$rc" -eq 0 ]; then
      grep -iE 'oom|killed process|out of memory' "$dmesg_tmp" > "$RAW/02-dmesg-oom.txt" 2>&1 || true
    else
      local reason
      reason="$(head -n 1 "$dmesg_err" 2>/dev/null)"
      skip "dmesg" "无权限或执行失败: ${reason:-未知原因}"
    fi
    rm -f "$dmesg_tmp" "$dmesg_err"
  else
    skip "dmesg" "命令不存在: dmesg"
  fi
}

collect_io_disk() {
  if have iostat; then
    run_cap $((SAMPLE_SECONDS + 15)) "04-iostat.txt" "iostat" iostat -x 1 "$SAMPLE_SECONDS"
  else
    skip "iostat" "命令不存在: iostat（sysstat 未安装）"
  fi

  run_cap 10 "05-df-hT.txt" "df -hT" df -PTh
  run_cap 10 "05-df-i.txt"  "df -i"  df -Pi
}

collect_network() {
  if have ss; then
    run_cap 10 "06-ss-summary.txt" "ss -s" ss -s
    {
      limit 15 ss -ant 2>/dev/null | awk 'NR>1{print $1}' | sort | uniq -c | sort -rn
    } > "$RAW/06-tcp-states.txt" 2>&1
  else
    skip "ss" "命令不存在: ss（iproute 未安装）"
  fi

  if have sar; then
    run_cap $((SAMPLE_SECONDS + 15)) "06-sar-net.txt" "sar" sar -n DEV 1 "$SAMPLE_SECONDS"
  else
    skip "sar" "命令不存在: sar（sysstat 未安装）"
  fi
}

collect_interrupt() {
  if [ -r /proc/interrupts ]; then
    cp /proc/interrupts "$RAW/07-interrupts.txt" 2>/dev/null || skip "interrupts" "复制失败: /proc/interrupts"
  else
    skip "interrupts" "不可读: /proc/interrupts"
  fi
  if [ -r /proc/softirqs ]; then
    cp /proc/softirqs "$RAW/07-softirqs.txt" 2>/dev/null || skip "softirqs" "复制失败: /proc/softirqs"
  else
    skip "softirqs" "不可读: /proc/softirqs"
  fi
}

# ---- 采集：JVM ----
collect_jvm() {
  if [ "$NO_JVM" -eq 1 ]; then
    skip "jvm" "按 --no-jvm 跳过"
    JVM_STATUS="skipped"
    return 0
  fi
  if ! have jps; then
    skip "jvm" "未找到 jps（JDK 工具不在 PATH）"
    JVM_STATUS="no-jps"
    return 0
  fi

  if ! limit 20 jps -l > "$RAW/10-jvm-jps.txt" 2>&1; then
    skip "jvm" "jps 执行失败"
    JVM_STATUS="error"
    return 0
  fi

  local pids
  pids="$(awk '$1 ~ /^[0-9]+$/ && $2 !~ /Jps$/ {print $1}' "$RAW/10-jvm-jps.txt" 2>/dev/null | sort -u)"
  if [ -z "$pids" ]; then
    skip "jvm" "未发现 Java 进程（若应用运行在容器内，宿主机 jps 不可见，见 --help 已知限制）"
    JVM_STATUS="no-procs"
    return 0
  fi
  JVM_STATUS="ok"

  local pid
  for pid in $pids; do
    # GC 采样
    if have jstat; then
      if ! limit $((SAMPLE_SECONDS + 15)) jstat -gcutil "$pid" 1000 "$SAMPLE_SECONDS" > "$RAW/11-jvm-jstat-$pid.txt" 2>&1; then
        skip "jstat($pid)" "执行失败或超时（权限或 JDK 版本差异）"
      fi
    else
      skip "jstat($pid)" "命令不存在: jstat"
    fi

    # JVM 参数（不用完整命令行，避免凭据入包）
    if have jcmd && limit 15 jcmd "$pid" VM.flags > "$RAW/12-jvm-flags-$pid.txt" 2>&1; then
      :
    elif have jinfo && limit 15 jinfo -flags "$pid" > "$RAW/12-jvm-flags-$pid.txt" 2>&1; then
      :
    else
      skip "jvm-flags($pid)" "jcmd/jinfo 不可用或执行失败"
    fi

    # 线程栈：3 次，间隔 3 秒；失败不自动降级 jstack -F
    if have jstack; then
      local i=1 jstack_ok=0
      while [ "$i" -le 3 ]; do
        if limit 20 jstack "$pid" > "$RAW/13-jvm-jstack-$pid-$i.txt" 2>&1; then
          jstack_ok=$((jstack_ok + 1))
        else
          rm -f "$RAW/13-jvm-jstack-$pid-$i.txt"
        fi
        if [ "$i" -lt 3 ]; then
          sleep 3
        fi
        i=$((i + 1))
      done
      if [ "$jstack_ok" -eq 0 ]; then
        skip "jstack($pid)" "3 次均失败（权限或 JDK 版本差异；不自动降级 -F）"
      fi
    else
      skip "jstack($pid)" "命令不存在: jstack"
    fi
  done
}

do_heap_dump() {
  if [ -z "$DUMP_PID" ]; then
    return 0
  fi
  local pid="$DUMP_PID"
  local info="$RAW/14-heap-dump.txt"
  echo "== heap dump (PID=$pid) ==" > "$info"

  if [ ! -d "/proc/$pid" ]; then
    echo "拒绝: /proc/$pid 不存在（进程不存在或权限不足）" >> "$info"
    skip "heap-dump($pid)" "PID 不存在或不可见"
    return 0
  fi
  if [ ! -r "/proc/$pid/comm" ] || [ "$(cat "/proc/$pid/comm" 2>/dev/null)" != "java" ]; then
    echo "拒绝: PID $pid 不是 java 进程或 /proc/$pid/comm 不可读" >> "$info"
    skip "heap-dump($pid)" "目标不是 java 进程"
    return 0
  fi

  local rss_kb
  rss_kb="$(ps -o rss= -p "$pid" 2>/dev/null | tr -d ' ')"
  case "$rss_kb" in ''|*[!0-9]*) rss_kb="" ;; esac
  if [ -z "$rss_kb" ]; then
    echo "拒绝: 无法读取进程 RSS" >> "$info"
    skip "heap-dump($pid)" "无法读取进程 RSS"
    return 0
  fi

  local need_kb=$((rss_kb * 2)) avail_kb
  avail_kb="$(df -Pk "$OUT" 2>/dev/null | awk 'NR==2 {print $4}')"
  case "$avail_kb" in ''|*[!0-9]*) avail_kb=0 ;; esac
  if [ "$avail_kb" -lt "$need_kb" ]; then
    echo "拒绝: 磁盘余量不足（可用 ${avail_kb} KB < 2×RSS ${need_kb} KB）" >> "$info"
    skip "heap-dump($pid)" "磁盘余量不足（可用 ${avail_kb}KB < 2×RSS ${need_kb}KB）"
    return 0
  fi

  local dumpfile="$OUT/heap-$pid.hprof"
  echo "警告: 即将对 PID $pid 执行堆转储（会触发 STW/Full GC，timeout 180s）: $dumpfile" >&2
  local rc=1
  if have jcmd && limit 180 jcmd "$pid" GC.heap_dump "$dumpfile" >> "$info" 2>&1; then
    rc=0
  elif have jmap && limit 180 jmap -dump:live,format=b,file="$dumpfile" "$pid" >> "$info" 2>&1; then
    rc=0
  fi

  if [ "$rc" -eq 0 ] && [ -s "$dumpfile" ]; then
    local size
    size="$(ls -lh "$dumpfile" 2>/dev/null | awk '{print $5}')"
    echo "结果: 成功，文件 ${dumpfile}（${size:-未知大小}）；未打入 tar 包，需单独取回" >> "$info"
  else
    echo "结果: 失败（见上方输出）" >> "$info"
    skip "heap-dump($pid)" "堆转储失败或超时"
  fi
}

# ---- 报告 ----
dash() { if [ -n "${1:-}" ]; then printf '%s' "$1"; else printf '—'; fi; }

add_attn() { # add_attn <指标> <当前值> <提示语> <参考>
  printf -- '- 需关注：%s = %s（%s；参考：%s）\n' "$1" "$2" "$3" "$4" >> "$ATTN_TMP"
}

build_jvm_section() {
  : > "$JVM_TMP"
  if [ "$JVM_STATUS" != "ok" ]; then
    case "$JVM_STATUS" in
      skipped)  echo '- 已按 `--no-jvm` 跳过 JVM 采集。' >> "$JVM_TMP" ;;
      no-jps)   echo '- 未找到 jps（JDK 工具不在 PATH），JVM 未采集。' >> "$JVM_TMP" ;;
      no-procs) echo '- 未发现 Java 进程（若应用运行在容器内，宿主机 jps 不可见，见 PT-10）。' >> "$JVM_TMP" ;;
      *)        echo '- JVM 采集失败，见「采集完成度与 skipped」。' >> "$JVM_TMP" ;;
    esac
    return 0
  fi

  echo '| PID | 主类 / Jar | Xmx / GC / OOM堆转储 | YGC / FGC（末次累计） | FGC 耗时 | 线程数 | 线程状态摘要 | 死锁 |' >> "$JVM_TMP"
  echo '| --- | --- | --- | --- | --- | --- | --- | --- |' >> "$JVM_TMP"

  local line pid maincls flags_card ffile hb maxheap gcsel hd
  local jfile jsum j_ygc j_fgc j_fgct j_gct j_fgc0 ygc_disp fgc_disp fgct_disp
  local sfile si i threadsc states deadlock blocked
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    case "$line" in *Jps) continue ;; esac
    pid="$(printf '%s' "$line" | awk '{print $1}')"
    case "$pid" in ''|*[!0-9]*) continue ;; esac
    maincls="$(printf '%s' "$line" | awk '{$1=""; sub(/^[ ]+/, ""); print}')"

    # JVM 参数
    ffile="$RAW/12-jvm-flags-$pid.txt"
    maxheap="—"; gcsel="—"; hd="—"
    if [ -r "$ffile" ]; then
      hb="$(grep -oE 'MaxHeapSize=[0-9]+' "$ffile" 2>/dev/null | head -n 1 | cut -d= -f2)"
      case "$hb" in
        ''|*[!0-9]*) ;;
        *) maxheap="$(awk -v b="$hb" 'BEGIN{printf "%.0f MiB", b/1048576}')" ;;
      esac
      gcsel="$(grep -oE '\-XX:\+Use[A-Za-z0-9]+GC' "$ffile" 2>/dev/null | head -n 1 | sed 's/^-XX:+//')"
      [ -n "$gcsel" ] || gcsel="—"
      if grep -q 'HeapDumpOnOutOfMemoryError' "$ffile" 2>/dev/null; then hd="on"; else hd="off"; fi
    fi
    flags_card="Xmx ${maxheap} / ${gcsel} / ${hd}"

    # jstat（区分 JDK8 的 10 列与 JDK9+ 的 11 列）
    jfile="$RAW/11-jvm-jstat-$pid.txt"
    j_ygc="—"; j_fgc="—"; j_fgct="—"; j_gct="—"; j_fgc0=""
    if [ -r "$jfile" ]; then
      jsum="$(awk '
        function isnum(x){ return x ~ /^[0-9.]+$/ }
        NF>=10 && isnum($3) {
          if (!seen) { seen=1; f_fgc=(NF>=11 ? $9 : $8) }
          if (NF>=11) { y=$7; f=$9; ft=$10; gt=$11 } else { y=$6; f=$8; ft=$9; gt=$10 }
        }
        END { if (seen) printf "%s %s %s %s %s", y, f, ft, gt, f_fgc }
      ' "$jfile" 2>/dev/null)"
      if [ -n "$jsum" ]; then
        read -r j_ygc j_fgc j_fgct j_gct j_fgc0 <<EOF
$jsum
EOF
      fi
    fi
    if [ "$j_fgc0" != "" ] && [ "$j_fgc" != "—" ]; then
      case "$j_fgc" in
        *[!0-9.]*) ;;
        *) case "$j_fgc0" in
             *[!0-9.]*) ;;
             *) if awk -v a="$j_fgc0" -v b="$j_fgc" 'BEGIN{exit !(b>a)}'; then
                  add_attn "Full GC（采样窗口内增长）" "PID ${pid}: FGC ${j_fgc0}→${j_fgc}" "累计值对比；频繁需查 GC 日志与堆内存" "references/jvm.md"
                fi ;;
           esac ;;
      esac
    fi
    ygc_disp="—"; fgc_disp="—"; fgct_disp="—"
    if [ "$j_ygc" != "—" ]; then
      ygc_disp="$j_ygc"; fgc_disp="$j_fgc"
      case "$j_fgct" in
        ''|*[!0-9.]*) ;;
        *) fgct_disp="${j_fgct}s（GCT ${j_gct}s）" ;;
      esac
    fi

    # jstack 汇总（取第一份成功快照）
    sfile=""
    for i in 1 2 3; do
      if [ -s "$RAW/13-jvm-jstack-$pid-$i.txt" ]; then
        sfile="$RAW/13-jvm-jstack-$pid-$i.txt"
        break
      fi
    done
    threadsc="—"; states="—"; deadlock="未检出"; blocked=0
    if [ -n "$sfile" ]; then
      threadsc="$(grep -c '^"' "$sfile" 2>/dev/null)"
      states="$(grep -oE 'java\.lang\.Thread\.State: [A-Z_]+' "$sfile" 2>/dev/null | awk '{print $2}' | sort | uniq -c | sort -rn | awk '{printf "%s:%s ", $2, $1}' | sed 's/ $//')"
      [ -n "$states" ] || states="—"
      blocked="$(grep -c 'java\.lang\.Thread\.State: BLOCKED' "$sfile" 2>/dev/null)"
      case "$blocked" in ''|*[!0-9]*) blocked=0 ;; esac
      if grep -qE 'Found one Java-level deadlock|Found [0-9]+ deadlock' "$sfile" 2>/dev/null; then
        deadlock="检出"
      fi
    fi
    if [ "$deadlock" = "检出" ]; then
      add_attn "JVM 死锁" "PID ${pid}" "jstack 检出 Java-level deadlock" "references/jvm.md"
    fi
    if [ "$blocked" -ge "$BLOCKED_WARN" ]; then
      add_attn "JVM BLOCKED 线程数" "PID ${pid}: ${blocked}" "大量 BLOCKED，查锁竞争" "references/jvm.md"
    fi

    echo "| ${pid} | ${maincls:-—} | ${flags_card} | ${ygc_disp} / ${fgc_disp} | ${fgct_disp} | ${threadsc} | ${states} | ${deadlock} |" >> "$JVM_TMP"
  done < "$RAW/10-jvm-jps.txt"
}

gen_report() {
  ATTN_TMP="$OUT/.attention.tmp"
  JVM_TMP="$OUT/.jvm.tmp"
  : > "$ATTN_TMP"

  local nproc_v load1 mem_total mem_avail mem_pct
  local vm_last vm_r vm_b vm_swpd vm_si vm_so vm_us vm_sy vm_id vm_wa vm_st vm_in vm_cs
  local io_util io_await iout
  local disk_use disk_mnt inode_use inode_mnt dfout diout
  local cw_cnt oom_hits elapsed end_epoch kernel os_desc report
  local _v_free _v_buff _v_cache _v_bi _v_bo
  local mem_disp disk_disp inode_disp

  # ---- 主机取值 ----
  nproc_v="$(nproc 2>/dev/null || getconf _NPROCESSORS_ONLN 2>/dev/null || echo '')"
  case "$nproc_v" in ''|*[!0-9]*) nproc_v="" ;; esac
  load1=""
  if [ -r /proc/loadavg ]; then
    load1="$(awk '{print $1}' /proc/loadavg 2>/dev/null)"
  fi

  mem_total=""; mem_avail=""; mem_pct=""
  if [ -r "$RAW/02-free.txt" ]; then
    mem_total="$(awk '/^Mem:/ {print $2; exit}' "$RAW/02-free.txt" 2>/dev/null)"
    mem_avail="$(awk '/^Mem:/ {print $7; exit}' "$RAW/02-free.txt" 2>/dev/null)"
  fi
  case "$mem_total" in ''|*[!0-9]*) mem_total="" ;; esac
  case "$mem_avail" in ''|*[!0-9]*) mem_avail="" ;; esac

  vm_last=""
  if [ -r "$RAW/02-vmstat.txt" ]; then
    vm_last="$(awk 'NF>=17 && $1 ~ /^[0-9]+$/ {line=$0} END{print line}' "$RAW/02-vmstat.txt" 2>/dev/null)"
    if [ -n "$vm_last" ]; then
      read -r vm_r vm_b vm_swpd _v_free _v_buff _v_cache vm_si vm_so _v_bi _v_bo vm_in vm_cs vm_us vm_sy vm_id vm_wa vm_st <<EOF
$vm_last
EOF
    fi
  else
    vm_r=""; vm_b=""; vm_swpd=""; vm_si=""; vm_so=""; vm_in=""; vm_cs=""
    vm_us=""; vm_sy=""; vm_id=""; vm_wa=""; vm_st=""
  fi

  io_util=""; io_await=""
  if [ -r "$RAW/04-iostat.txt" ]; then
    iout="$(awk '
      /^avg-cpu/ { next }
      /^Device/ { u=0; a=0; for (i=1;i<=NF;i++) { if ($i=="%util") u=i; if ($i=="await") a=i } next }
      u>0 && $u ~ /^[0-9.]+$/ {
        seen=1
        if ($u+0 > mu) mu=$u+0
        if (a>0 && $a ~ /^[0-9.]+$/ && $a+0 > ma) ma=$a+0
      }
      END { if (seen) printf "%.1f %.1f", mu+0, ma+0 }
    ' "$RAW/04-iostat.txt" 2>/dev/null)"
    if [ -n "$iout" ]; then
      read -r io_util io_await <<EOF
$iout
EOF
    fi
  fi

  disk_use=""; disk_mnt=""; inode_use=""; inode_mnt=""
  if [ -r "$RAW/05-df-hT.txt" ]; then
    dfout="$(awk '
      NR>1 && $2 != "tmpfs" && $2 != "devtmpfs" {
        p=$6; gsub(/%/,"",p)
        if (p ~ /^[0-9]+$/ && p+0 > m) { m=p+0; mm=$7 }
      }
      END { if (m != "") printf "%s %s", m, mm }
    ' "$RAW/05-df-hT.txt" 2>/dev/null)"
    if [ -n "$dfout" ]; then
      read -r disk_use disk_mnt <<EOF
$dfout
EOF
    fi
  fi
  if [ -r "$RAW/05-df-i.txt" ]; then
    diout="$(awk '
      NR>1 {
        p=$5; gsub(/%/,"",p)
        if (p ~ /^[0-9]+$/ && p+0 > m) { m=p+0; mm=$6 }
      }
      END { if (m != "") printf "%s %s", m, mm }
    ' "$RAW/05-df-i.txt" 2>/dev/null)"
    if [ -n "$diout" ]; then
      read -r inode_use inode_mnt <<EOF
$diout
EOF
    fi
  fi

  cw_cnt=""
  if [ -r "$RAW/06-tcp-states.txt" ]; then
    cw_cnt="$(awk '$2=="CLOSE-WAIT" {print $1; exit}' "$RAW/06-tcp-states.txt" 2>/dev/null)"
    case "$cw_cnt" in ''|*[!0-9]*) cw_cnt="0" ;; esac
  fi

  oom_hits=""
  if [ -r "$RAW/02-dmesg-oom.txt" ]; then
    oom_hits="$(wc -l < "$RAW/02-dmesg-oom.txt" 2>/dev/null | tr -d ' ')"
    case "$oom_hits" in ''|*[!0-9]*) oom_hits="" ;; esac
  fi

  # ---- 命中阈值 → 需关注项 ----
  if [ -n "$load1" ] && [ -n "$nproc_v" ]; then
    if awk -v l="$load1" -v n="$nproc_v" -v r="$LOAD_RATIO_WARN" 'BEGIN{exit !(n>0 && l > n*r)}'; then
      add_attn "load1 > 核数" "load1=${load1}, 核数=${nproc_v}" "高负载；结合 CPU 空闲与 D 状态判断是否 IO/swap" "references/host-metrics.md"
    fi
  fi
  if [ -n "$mem_total" ] && [ -n "$mem_avail" ] && [ "$mem_total" -gt 0 ]; then
    mem_pct="$(awk -v a="$mem_avail" -v t="$mem_total" 'BEGIN{printf "%.1f", a*100/t}')"
    if awk -v p="$mem_pct" -v w="$MEM_AVAIL_PCT_WARN" 'BEGIN{exit !(p < w)}'; then
      add_attn "MemAvailable 占比过低" "${mem_avail}/${mem_total} MiB (${mem_pct}%)" "可用内存不足，查 swap 与 OOM" "references/host-metrics.md"
    fi
  fi
  case "${vm_si:-}" in
    ''|*[!0-9]*) ;;
    *) case "${vm_so:-}" in
         ''|*[!0-9]*) ;;
         *) if [ $((vm_si + vm_so)) -gt 0 ]; then
              add_attn "swap si/so 非 0" "si=${vm_si}, so=${vm_so} KB/s" "正在使用 swap，内存可能不足" "references/host-metrics.md"
            fi ;;
       esac ;;
  esac
  if [ -n "${vm_r:-}" ] && [ -n "$nproc_v" ]; then
    if [ "$vm_r" -gt "$nproc_v" ]; then
      add_attn "vmstat r > 核数" "r=${vm_r}, 核数=${nproc_v}" "运行队列排队，CPU 可能饱和" "references/host-metrics.md"
    fi
  fi
  if [ -n "$io_util" ]; then
    if awk -v u="$io_util" -v w="$IO_UTIL_WARN" 'BEGIN{exit !(u >= w)}'; then
      add_attn "iostat 最大 %util" "${io_util}%" "接近饱和；SSD 需结合 await 判断" "references/host-metrics.md"
    fi
    if awk -v a="$io_await" -v w="$IO_AWAIT_WARN" 'BEGIN{exit !(a >= w)}'; then
      add_attn "iostat 最大 await" "${io_await} ms" "IO 等待偏长" "references/host-metrics.md"
    fi
  fi
  if [ -n "$disk_use" ] && [ "$disk_use" -ge "$DISK_USE_WARN" ]; then
    add_attn "磁盘 Use%" "${disk_mnt} ${disk_use}%" "磁盘容量使用偏高" "references/host-metrics.md"
  fi
  if [ -n "$inode_use" ] && [ "$inode_use" -ge "$INODE_USE_WARN" ]; then
    add_attn "inode IUse%" "${inode_mnt} ${inode_use}%" "inode 使用偏高，大量小文件风险" "references/host-metrics.md"
  fi
  if [ -n "$cw_cnt" ] && [ "$cw_cnt" -ge "$CLOSE_WAIT_WARN" ]; then
    add_attn "CLOSE_WAIT 计数" "$cw_cnt" "大量 CLOSE_WAIT，应用可能未关闭连接" "references/host-metrics.md"
  fi
  if [ -n "$oom_hits" ] && [ "$oom_hits" -gt 0 ]; then
    add_attn "dmesg 命中 OOM" "${oom_hits} 行" "内核曾杀进程，查 /var/log/messages 与内存" "references/host-metrics.md"
  fi

  # ---- JVM 摘要 + JVM 相关需关注项 ----
  build_jvm_section

  # ---- 展示串 ----
  if [ -n "$mem_total" ] && [ -n "$mem_avail" ]; then
    mem_disp="${mem_avail} / ${mem_total} MiB（${mem_pct}%）"
  else
    mem_disp="—"
  fi
  if [ -n "$disk_use" ]; then disk_disp="${disk_use}%（${disk_mnt:-—}）"; else disk_disp="—"; fi
  if [ -n "$inode_use" ]; then inode_disp="${inode_use}%（${inode_mnt:-—}）"; else inode_disp="—"; fi

  # ---- 报告元信息 ----
  end_epoch="$(date +%s 2>/dev/null || echo "$START_EPOCH")"
  elapsed=$((end_epoch - START_EPOCH))
  [ "$elapsed" -ge 0 ] || elapsed=0
  kernel="$(uname -r 2>/dev/null)"
  os_desc=""
  if [ -r /etc/os-release ]; then
    os_desc="$(grep -E '^PRETTY_NAME=' /etc/os-release 2>/dev/null | head -n 1 | cut -d= -f2- | tr -d '"')"
  fi
  [ -n "$os_desc" ] || os_desc="$(head -n 1 /etc/centos-release 2>/dev/null)"
  report="$OUT/report.md"

  {
    echo "# 诊断报告：${HOST_RAW}"
    echo
    echo "## 1. 采集概览"
    echo
    echo "| 项 | 值 |"
    echo "| --- | --- |"
    echo "| 主机名 | ${HOST_RAW} |"
    echo "| 采集时间 | $(date '+%F %T %z') |"
    echo "| 耗时 | ${elapsed} 秒 |"
    echo "| 执行用户 | $(id -un 2>/dev/null || echo unknown)（root: $([ "$(id -u 2>/dev/null || echo 1)" = "0" ] && echo 是 || echo 否)） |"
    echo "| 脚本参数 | seconds=${SAMPLE_SECONDS}, no_jvm=${NO_JVM}, heap_dump_pid=${DUMP_PID:-无} |"
    echo "| 系统 | $(dash "$os_desc") |"
    echo "| 内核 | $(dash "$kernel") |"
    echo
    echo '> 容器边界：本脚本只采宿主机侧进程；Java 若运行在容器内，宿主机 jps 不可见。'
    echo
    echo "## 2. 需关注项汇总"
    echo
    if [ -s "$ATTN_TMP" ]; then
      cat "$ATTN_TMP"
    else
      echo "- 无命中阈值提示的项（阈值提示不等于正常，仍需核对原始指标与平台数据）。"
    fi
    echo
    echo '> 以上为阈值提示，不是根因结论；逐条核对 `raw/` 原始输出与平台数据（PT-8）。'
    echo
    echo "## 3. 主机指标"
    echo
    echo "| 指标 | 当前值 |"
    echo "| --- | --- |"
    echo "| 负载 load1 / 核数 | $(dash "$load1") / $(dash "$nproc_v") |"
    echo "| 内存 Available / Total（MiB） | ${mem_disp} |"
    echo "| swap si / so（KB/s，vmstat 末行） | $(dash "$vm_si") / $(dash "$vm_so") |"
    echo "| vmstat r / b（末行） | $(dash "$vm_r") / $(dash "$vm_b") |"
    echo "| CPU us / sy / id / wa / st（vmstat 末行 %） | $(dash "$vm_us") / $(dash "$vm_sy") / $(dash "$vm_id") / $(dash "$vm_wa") / $(dash "$vm_st") |"
    echo "| iostat 最大 %util / await（ms） | $(dash "$io_util") / $(dash "$io_await") |"
    echo "| 磁盘最大 Use%（挂载点） | ${disk_disp} |"
    echo "| inode 最大 IUse%（挂载点） | ${inode_disp} |"
    echo "| CLOSE_WAIT 计数 | $(dash "$cw_cnt") |"
    if [ -n "$oom_hits" ]; then
      echo "| dmesg OOM 命中行数 | ${oom_hits} |"
    else
      echo "| dmesg OOM 命中行数 | 未采集（见 skipped，常见为无权限） |"
    fi
    echo
    echo '原始输出见 `raw/`：'
    echo '- `raw/01-basic.txt` `raw/02-free.txt` `raw/02-vmstat.txt` `raw/02-dmesg-oom.txt`'
    echo '- `raw/03-top.txt` `raw/03-mpstat.txt` `raw/03-pidstat.txt`'
    echo '- `raw/04-iostat.txt` `raw/05-df-hT.txt` `raw/05-df-i.txt`'
    echo '- `raw/06-ss-summary.txt` `raw/06-tcp-states.txt` `raw/06-sar-net.txt`'
    echo '- `raw/07-interrupts.txt` `raw/07-softirqs.txt`'
    echo
    echo "## 4. JVM 摘要"
    echo
    cat "$JVM_TMP"
    echo
    echo "## 5. 采集完成度与 skipped"
    echo
    if [ -s "$SKIPPED_FILE" ]; then
      echo "| 项目 | 原因 |"
      echo "| --- | --- |"
      while IFS='|' read -r sk_item sk_reason; do
        echo "| ${sk_item} | ${sk_reason} |"
      done < "$SKIPPED_FILE"
    else
      echo "- 全部采集项成功，无跳过。"
    fi
    echo
    echo "## 6. 增强工具探测与下一步"
    echo
    echo "| 工具 | 是否可用 |"
    echo "| --- | --- |"
    while IFS='=' read -r tname tval; do
      if [ "$tval" = "yes" ]; then tv="可用"; else tv="未找到"; fi
      echo "| ${tname} | ${tv} |"
    done < "$RAW/00-tools.txt"
    echo
    echo "下一步："
    echo '- 把诊断包带回本地先读第 2 节「需关注项汇总」与第 5 节「采集完成度」，再按决策表逐条核对 `raw/` 原始输出（`references/symptom-matrix.md`）。'
    echo '- 若需要更深的 JVM 诊断：Arthas（方法耗时/线程）、async-profiler（CPU/分配采样火焰图）；系统全景可用 sos report（见 `references/tools.md`）。'
    echo '- 若 Java 运行在容器内（宿主机 jps 看不到）：进容器执行或使用 Arthas（PT-10）。'
    echo '- 报告中的阈值提示不是根因结论，结论须附证据（PT-4 / PT-8）。'
  } > "$report" 2>&1

  rm -f "$ATTN_TMP" "$JVM_TMP"
}

create_tarball() {
  TARBALL="$OUT_ROOT/$BASE.tar.gz"
  if ! have tar; then
    skip "tar" "命令不存在: tar"
    TARBALL=""
    return 1
  fi
  if tar -czf "$TARBALL" -C "$OUT_ROOT" --exclude "$BASE/heap-*.hprof" "$BASE" >/dev/null 2>&1; then
    return 0
  fi
  rm -f "$TARBALL" 2>/dev/null
  TARBALL=""
  skip "tar" "打包失败，目录已保留"
  return 1
}

# ---- 主流程 ----
collect_basic
collect_tools
collect_cpu
collect_memory
collect_io_disk
collect_network
collect_interrupt
collect_jvm
do_heap_dump
gen_report
create_tarball

echo ""
echo "采集完成（脚本 ${SCRIPT_VERSION}）"
echo "报告: $OUT/report.md"
echo "原始输出: $RAW/"
if [ -n "$TARBALL" ]; then
  echo "诊断包: $TARBALL"
else
  echo "诊断包: 未生成（目录已保留：$OUT）"
fi
for hf in "$OUT"/heap-*.hprof; do
  if [ -f "$hf" ]; then
    echo "注意: 堆转储文件未打入 tar 包，需单独取回: $hf"
  fi
done
echo "下一步: 把诊断包（或整个目录）带回本地，先读 report.md 的「需关注项汇总」与「采集完成度」，再按 prod-troubleshooting 技能核对 raw/ 原始输出。"
