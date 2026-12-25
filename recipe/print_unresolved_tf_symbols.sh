#!/bin/bash
# Debugging aid, run by build_common.sh after the libtensorflow (non-pywrap)
# Bazel pass, whether or not it failed. List the TensorFlow symbols that
# libtensorflow_framework references but does not define, and on macOS also
# the symbols that libtensorflow, libtensorflow_cc and the op-gen tools leave
# to be looked up at run time (on Linux, those do not link with undefined
# symbols). Each one is code a library should have linked in (TF 2.21's had
# none), but the build reports at most the first: Linux tools fail with one
# "symbol lookup error" (CUDA builds bind lazily and may not fail at all), and
# macOS tools crash, since -undefined dynamic_lookup defers missing symbols to
# run time.
# Prints only; never fails.

[[ -d bazel-out ]] || cd "${SRC_DIR:-.}" 2>/dev/null || exit 0
[[ -d bazel-out ]] || exit 0

shopt -s nullglob

# Linux: strong undefined dynamic symbols (weak ones may stay unresolved)
# in the TensorFlow, TSL, XLA, StreamExecutor, TFRT and MLIR namespaces, or
# from TensorFlow's C APIs.
tf_symbols='(^|[^A-Za-z0-9_])(tensorflow|tsl|xla|stream_executor|tfrt|mlir)::|^(TF|TFE|TSL|SE|SP)_[A-Za-z]'

# macOS: the symbols that nm -m marks "(dynamically looked up)", i.e. that
# the linker found in none of the libraries it was given. Only an LLVM nm
# (llvm-nm, or Xcode's nm) marks them; the cctools nm that ${NM} names does not.
dynamic_lookups() {
  "${nm_tool}" -m "$1" | awk '{
    for (i = 2; i <= NF; i++) if ($i == "(dynamically") print $(i - 1)
  }'
}
demangle() {
  if command -v c++filt >/dev/null 2>&1; then c++filt; else cat; fi
}

case "${target_platform}" in
  osx-*)
    nm_tool=""
    for candidate in llvm-nm "$(xcrun --find llvm-nm 2>/dev/null)" /usr/bin/nm; do
      if [[ -n "${candidate}" ]] && "${candidate}" --version 2>/dev/null | grep -q LLVM; then
        nm_tool="${candidate}"
        break
      fi
    done
    if [[ -z "${nm_tool}" ]]; then
      echo "==== no LLVM nm found, cannot list the symbols looked up at run time"
      exit 0
    fi
    for lib in bazel-out/*/bin/tensorflow/libtensorflow{_framework,_cc,}.*.dylib; do
      [[ -f "${lib}" && ! -L "${lib}" ]] || continue
      echo "==== symbols ${lib} looks up at run time:"
      if ! "${nm_tool}" -m "${lib}" >/dev/null; then
        echo "(${nm_tool} failed)"
        continue
      fi
      syms=$(dynamic_lookups "${lib}" | sort -u | demangle)
      echo "${syms:-(none)}" | head -n 300
    done
    echo "==== symbols the op-gen tools look up at run time (number of tools, symbol):"
    syms=$(
      find bazel-out/*/bin/tensorflow -type f -name '*_gen_cc' -perm -u+x 2>/dev/null |
        while IFS= read -r tool; do dynamic_lookups "${tool}" | sort -u; done |
        sort | uniq -c | sort -rn | demangle
    )
    echo "${syms:-(none)}" | head -n 300
    ;;
  *)
    nm_tool="${NM:-nm}"
    command -v "${nm_tool}" >/dev/null 2>&1 || nm_tool="nm"
    for lib in bazel-out/*/bin/tensorflow/libtensorflow_framework.so.*; do
      [[ -f "${lib}" && ! -L "${lib}" && "${lib}" != *.params ]] || continue
      echo "==== TensorFlow symbols undefined in ${lib}:"
      if ! undefined=$("${nm_tool}" -D --undefined-only -C "${lib}"); then
        echo "(${nm_tool} failed)"
        continue
      fi
      syms=$(echo "${undefined}" | sed -n 's/^ *U //p' | grep -E "${tf_symbols}" | sort -u)
      echo "${syms:-(none)}" | head -n 300
    done
    ;;
esac
exit 0
