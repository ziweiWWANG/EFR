#!/usr/bin/env bash
# Download one EFR sequence (events_raw.txt + bias.txt) from the authors'
# public Google Drive folder:
#   https://drive.google.com/drive/folders/1S2LiKrteh4N23SOghA0xU7rC1Q8trNCR
# Usage: fetch_data.sh <data_id 01..05> <target dir>
set -euo pipefail
id="${1:-02}"
dest="${2:-${EFR_DATA_DIR:-/data}}/${id}"
mkdir -p "$dest"
case "$id" in
  01) raw=1Cr8mGsCBKdX2h6fXiu-hX7Zx855dW6Vt; bias=1JH6fEbi3F4PNf-BA8-x_E11CQ7J5ufGg ;;
  02) raw=1XmVQ0ELP05rKpIfBwrIeoaEjTgV1aTql; bias=1xcYPEUM3CEoe_5C51vtignENlwxyB6KP ;;
  03) raw=1b9tn6b0f7vLz9bAPrYtJbf5s-ze3dPaE; bias=1BAo6wsmziGEbEA-VbjXLXN9McRRF6o9H ;;
  04) raw=1AeVAG1elAJNIePnkvNjOROzz2XxTr1qp; bias=1D_E75e4tTmTFx7Ewp2yJ6EHhiB9x_qYF ;;
  05) raw=1Bw1oR7B34D2Eatl5brLA5ivTNAaz8t0Q; bias=1eKBAbegJJXJx-x6yBfYdYLLmP_JIYX1b ;;
  *) echo "[fetch] unknown data_id $id (expected 01..05)" >&2; exit 2 ;;
esac
[ -s "$dest/bias.txt" ] || gdown --no-cookies -q "$bias" -O "$dest/bias.txt"
[ -s "$dest/events_raw.txt" ] || gdown --no-cookies -q "$raw" -O "$dest/events_raw.txt"
ls -l "$dest"
