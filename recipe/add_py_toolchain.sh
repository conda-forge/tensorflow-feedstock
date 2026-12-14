#!/bin/bash
#
# Create a Python toolchain in the current working directory.

mkdir -p py_toolchain
cp $RECIPE_DIR/py_toolchain.bzl py_toolchain/BUILD
sed -i "s;@@SRC_DIR@@;$SRC_DIR;" py_toolchain/BUILD
# The toolchain runs ${PYTHON} (see python.shebang), so declare its version.
PYTHON_VERSION_INFO=$(${PYTHON} -c 'import sys; v = sys.version_info; print("{" + ", ".join("\"%s\": \"%s\"" % (k, getattr(v, k)) for k in ("major", "minor", "micro", "releaselevel", "serial")) + "}")')
sed -i "s;@@PYTHON_VERSION_INFO@@;${PYTHON_VERSION_INFO};" py_toolchain/BUILD

cat > python.shebang <<EOF
#!/bin/bash
export PYTHONSAFEPATH=1
${PYTHON} "\$@"
EOF
chmod +x python.shebang

cat >> .bazelrc <<EOF
build --extra_toolchains=//py_toolchain:py_toolchain
EOF
