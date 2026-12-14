# rules_python's py_runtime/py_runtime_pair, not Bazel's builtin ones (as in
# jaxlib-feedstock): TF 2.22.0's rules_python 2.2.0 reads interpreter_version_info
# and implementation_name from the toolchain's PyRuntimeInfo (pip environment
# markers, and the per-binary venv that bootstrap_impl=script creates), and
# the builtin provider has neither.
load("@rules_python//python:py_runtime.bzl", "py_runtime")
load("@rules_python//python:py_runtime_pair.bzl", "py_runtime_pair")

py_runtime(
    name = "python3",
    python_version = "PY3",
    interpreter_path = '@@SRC_DIR@@/python.shebang',
    stub_shebang = '#!@@SRC_DIR@@/python.shebang',
    # sys.version_info of the ${PYTHON} behind python.shebang (filled in by
    # add_py_toolchain.sh); nothing sets --python_version to derive it from.
    interpreter_version_info = @@PYTHON_VERSION_INFO@@,
)

py_runtime_pair(
    name = "py_runtime_pair",
    py3_runtime = ":python3",
)

toolchain(
    name = "py_toolchain",
    toolchain = ":py_runtime_pair",
    toolchain_type = "@rules_python//python:toolchain_type",
)
