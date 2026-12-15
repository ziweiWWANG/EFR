#!/usr/bin/env bash
# Headless EFR demo: fetch a sequence, run the comb filter, sort the output
# (sort_zip_event.py) and report flicker attenuation (evaluate.py).
# The upstream binary and script read ../configs/EFR_config.yaml and ../data/<id>/
# relative to the working directory, so a scratch tree with that layout is built.
set -euo pipefail
EFR_ROOT=/EFR
DATA_ID="${EFR_DATA_ID:-02}"
TS_START="${EFR_TS_START:-0}"
TS_END="${EFR_TS_END:-2.5}"
DATA_DIR="${EFR_DATA_DIR:-/data}"
OUT="${EFR_OUTPUT_DIR:-$(mktemp -d)}"
mkdir -p "$OUT"
echo "[demo] data_id=$DATA_ID window=${TS_START}-${TS_END}s data=$DATA_DIR output=$OUT"

if [ ! -s "$DATA_DIR/$DATA_ID/events_raw.txt" ]; then
  "$EFR_ROOT/docker/fetch_data.sh" "$DATA_ID" "$DATA_DIR"
fi

# scratch tree: $OUT/{configs,data/<id>,build}
mkdir -p "$OUT/configs" "$OUT/data/$DATA_ID" "$OUT/build"
ln -sf "$DATA_DIR/$DATA_ID/events_raw.txt" "$OUT/data/$DATA_ID/events_raw.txt"
COMPUTE_BIAS="${EFR_COMPUTE_BIAS:-0}"
if [ "$COMPUTE_BIAS" = "0" ] && [ -s "$DATA_DIR/$DATA_ID/bias.txt" ]; then
  cp "$DATA_DIR/$DATA_ID/bias.txt" "$OUT/data/$DATA_ID/bias.txt"; LOAD_BIAS=1
else
  LOAD_BIAS=0
fi
sed -e "s/^data_id:.*/data_id: \"$DATA_ID\"/" \
    -e "s/^process_ts_start:.*/process_ts_start: $TS_START/" \
    -e "s/^process_ts_end:.*/process_ts_end: $TS_END/" \
    -e "s/^load_or_compute_bias:.*/load_or_compute_bias: $LOAD_BIAS/" \
    "$EFR_ROOT/configs/EFR_config.yaml" > "$OUT/configs/EFR_config.yaml"
cat "$OUT/configs/EFR_config.yaml"

cd "$OUT/build"
start=$(date +%s.%N)
"$EFR_ROOT/build/event_camera_comb_filter" | tail -n 3
end=$(date +%s.%N)
echo "[demo] comb filter wall time: $(python3 -c "print(f'{$end-$start:.1f}')") s"
python3 "$EFR_ROOT/sort_zip_event.py"

python3 "$EFR_ROOT/docker/evaluate.py" \
  --raw "$OUT/data/$DATA_ID/events_raw.txt" \
  --filtered "$OUT/data/$DATA_ID/events_filter_sort.txt" \
  --t0 "$TS_START" --t1 "$TS_END"
