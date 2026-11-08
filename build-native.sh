#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
revision=7d7f0287530bc8981690f361d8c1627dbae1c99a
source_dir=.local/llama.cpp
cmake=.local/native-tools/bin/cmake
if [ ! -x "$cmake" ]; then
    python3 -m venv .local/native-tools
    .local/native-tools/bin/pip install --disable-pip-version-check 'cmake==3.31.6'
fi
if [ ! -d "$source_dir/.git" ]; then
    git init "$source_dir"
    git -C "$source_dir" remote add origin https://github.com/ggml-org/llama.cpp.git
fi
if [ "$(git -C "$source_dir" rev-parse HEAD 2>/dev/null || true)" != "$revision" ]; then
    git -C "$source_dir" fetch --depth 1 origin "$revision"
    git -C "$source_dir" checkout --detach "$revision"
fi
if [ -n "$(git -C "$source_dir" status --porcelain --untracked-files=no)" ]; then
    echo 'Refusing modified llama.cpp source.' >&2; exit 1
fi
"$cmake" -S "$source_dir" -B .local/llama-build -DCMAKE_BUILD_TYPE=Release -DCMAKE_OSX_DEPLOYMENT_TARGET=14.0 \
    -DBUILD_SHARED_LIBS=OFF -DLLAMA_BUILD_TESTS=OFF -DLLAMA_BUILD_SERVER=OFF \
    -DLLAMA_BUILD_EXAMPLES=ON -DLLAMA_OPENSSL=OFF -DGGML_METAL_EMBED_LIBRARY=ON
"$cmake" --build .local/llama-build --config Release --target llama-completion -j 8
# A distributed binary must never depend on a developer's Homebrew libraries.
if otool -L .local/llama-build/bin/llama-completion | tail -n +2 | awk '{print $1}' | rg -v '^(/System/Library/|/usr/lib/)' ; then
    echo 'Unexpected external native dependency.' >&2; exit 1
fi
