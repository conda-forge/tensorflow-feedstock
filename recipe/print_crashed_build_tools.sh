#!/bin/bash
# Debugging aid, macOS only, run by build_common.sh when the libtensorflow
# (non-pywrap) Bazel pass fails. TF 2.22.0's exec-config op generators
# (e.g. //tensorflow/cc:ops/math_ops_gen_cc) segfault there, and the Bazel log
# shows nothing beyond "Segmentation fault: 11". Print where they crashed:
# first the crash reports macOS wrote since $1 (a marker file touched before
# the pass started); if there are none, re-run the first failed
# tensorflow/cc op-wrapper genrule command with a signal handler injected that
# prints a backtrace (a debugger may lack permission on CI). Never fails.

marker="$1"
found=0

while IFS= read -r ips; do
  found=1
  echo "==== crash report: ${ips}"
  "${PYTHON}" - "${ips}" <<'EOF' || head -c 20000 "${ips}"
import json
import sys

with open(sys.argv[1]) as f:
    f.readline()  # one-line JSON header
    report = json.load(f)
images = report.get("usedImages", [])
print("process:", report.get("procPath"))
print("exception:", json.dumps(report.get("exception")))
print("termination:", json.dumps(report.get("termination")))
if report.get("vmRegionInfo"):
    print("vm region:", report["vmRegionInfo"])
thread = report["threads"][report.get("faultingThread", 0)]
for i, frame in enumerate(thread.get("frames", [])[:60]):
    idx = frame.get("imageIndex", -1)
    image = images[idx] if 0 <= idx < len(images) else {}
    print("#%-3d %-36s %s + %s" % (
        i, image.get("name", image.get("path", "?")), frame.get("symbol", "?"),
        frame.get("symbolLocation", frame.get("imageOffset"))))
EOF
done < <(find "${HOME}/Library/Logs/DiagnosticReports" /Library/Logs/DiagnosticReports \
           -name '*.ips' -newer "${marker}" 2>/dev/null | head -n 5)

if [[ "${found}" == 0 ]]; then
  echo "==== no crash reports found; re-running a failed op generator"
  handler_dir=$(mktemp -d) || exit 0
  cat > "${handler_dir}/handler.c" <<'EOF'
#include <execinfo.h>
#include <signal.h>
#include <unistd.h>
static void handler(int sig) {
  static const char msg[] = "\n*** fatal signal, backtrace:\n";
  void* frames[128];
  int n = backtrace(frames, 128);
  write(2, msg, sizeof(msg) - 1);
  backtrace_symbols_fd(frames, n, 2);
  _exit(128 + sig);
}
__attribute__((constructor)) static void install(void) {
  signal(SIGSEGV, handler);
  signal(SIGBUS, handler);
  signal(SIGILL, handler);
  signal(SIGABRT, handler);
}
EOF
  "${CC:-cc}" ${CFLAGS:-} -dynamiclib -o "${handler_dir}/handler.dylib" "${handler_dir}/handler.c" ||
    /usr/bin/clang -dynamiclib -o "${handler_dir}/handler.dylib" "${handler_dir}/handler.c" || exit 0
  execroot=$(bazel info execution_root 2>/dev/null) && cd "${execroot}" || exit 0
  for script in bazel-out/*/bin/tensorflow/cc/*_genrule.genrule_script.sh; do
    [[ -f "${script}" ]] || continue
    name=$(basename "${script}" _genrule.genrule_script.sh)
    # A genrule whose output is missing did not succeed.
    [[ -e "$(dirname "${script}")/ops/${name}.cc" ]] && continue
    echo "==== ${script}"
    # Line 2 of the script is the tool's command line (the line Bazel's
    # "line 2: ... Segmentation fault" refers to); expand it into "$@".
    eval "set -- $(sed -n 2p "${script}")"
    # bash execs the tool itself: macOS drops DYLD_* when running a
    # SIP-protected program such as env or perl, so no wrapper.
    DYLD_INSERT_LIBRARIES="${handler_dir}/handler.dylib" "$@" &
    tool_pid=$!
    (sleep 900 && kill "${tool_pid}") 2>/dev/null &
    watchdog_pid=$!
    wait "${tool_pid}"
    echo "==== exit status: $?"
    pkill -P "${watchdog_pid}" 2>/dev/null  # stop the watchdog's sleep
    break
  done
fi
exit 0
