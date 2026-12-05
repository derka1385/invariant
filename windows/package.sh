#!/bin/bash
set -euo pipefail

root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
if [[ $# -ne 2 ]]; then
    echo "Usage: bash windows/package.sh OUTPUT.exe|OUTPUT.zip node-v24.22.3-win-x64.zip" >&2
    exit 2
fi
output="$(cd -- "$(dirname -- "$1")" && pwd -P)/$(basename -- "$1")"
runtime="$(cd -- "$(dirname -- "$2")" && pwd -P)/$(basename -- "$2")"
case "$output" in
    *.zip|*.exe) ;;
    *) echo "Output must end in .exe or .zip" >&2; exit 2 ;;
esac
expected=e612af99f626ab415ea225af6bce5c971feb448cb5cae250bb1c3fa50c5f7d9f
actual="$(shasum -a 256 "$runtime" | cut -d ' ' -f 1)"
[[ "$actual" == "$expected" ]] || { echo "Unexpected Windows Node archive checksum" >&2; exit 1; }
scratch="$(mktemp -d)"
trap 'rm -rf -- "$scratch"' EXIT
package="$scratch/INVARIANT Windows Preview"
mkdir -p "$package/runtime" "$package/synchack/node_modules"
cp "$root/windows/Start-INVARIANT.cmd" "$root/windows/README.txt" "$package/"
cp "$root/synchack/package.json" "$package/synchack/"
for dir in client-core server shared; do
    mkdir -p "$package/synchack/$dir"
    cp "$root/synchack/$dir/"*.ts "$package/synchack/$dir/"
done
mkdir -p "$package/synchack/client-core/ui"
cp "$root/synchack/client-core/ui/index.html" "$package/synchack/client-core/ui/"
cp -R "$root/synchack/node_modules/ws" "$package/synchack/node_modules/"
unzip -p "$runtime" node-v24.22.3-win-x64/node.exe > "$package/runtime/node.exe"
unzip -p "$runtime" node-v24.22.3-win-x64/LICENSE > "$package/runtime/LICENSE.txt"
if [[ "$output" == *.exe ]]; then
    (cd "$package" && zip -q -r -X "$scratch/companion.zip" runtime synchack)
    cp "$root/windows/launcher.go" "$scratch/"
    (
        cd "$scratch"
        GOOS=windows GOARCH=amd64 CGO_ENABLED=0 GOTOOLCHAIN=local \
            "${INVARIANT_GO:-go}" build -trimpath -o INVARIANT.exe launcher.go
    )
    mv "$scratch/INVARIANT.exe" "$output"
else
    (cd "$scratch" && zip -q -r -X "$scratch/package.zip" 'INVARIANT Windows Preview')
    mv "$scratch/package.zip" "$output"
fi
printf '%s\n' "$output"
