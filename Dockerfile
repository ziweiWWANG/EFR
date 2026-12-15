# EFR: A Linear Comb Filter for Event Flicker Removal (ICRA 2022) -- headless CPU demo.
#
# Build:   docker build -t efr .
#
# Run the demo (downloads sequence 02 from the authors' public Google Drive
# folder, ~400 MB, into the /data volume; runs the comb filter on 0-2.5 s;
# sorts the output; compares flicker power at 100/200/300 Hz raw vs filtered):
#          docker run --rm -v "$PWD/data:/data" efr
#
# Other sequences (01..05) / time windows:
#          docker run --rm -v "$PWD/data:/data" -e EFR_DATA_ID=01 -e EFR_TS_END=2.0 efr
#
# Use your own data: put <id>/events_raw.txt (+ optional <id>/bias.txt) under the
# mounted folder and set EFR_DATA_ID=<id> (EFR_COMPUTE_BIAS=1 if no bias.txt).
# Outputs go to $EFR_OUTPUT_DIR (default: a fresh temporary directory, printed).

FROM ubuntu:22.04

ENV DEBIAN_FRONTEND=noninteractive \
    PIP_NO_CACHE_DIR=1 \
    EFR_DATA_DIR=/data

RUN apt-get update && apt-get install -y --no-install-recommends \
        build-essential cmake libopencv-dev libyaml-cpp-dev \
        python3 python3-pip python3-numpy python3-pandas python3-yaml ca-certificates \
    && rm -rf /var/lib/apt/lists/* \
    && pip3 install "gdown==5.2.0"

COPY . /EFR
WORKDIR /EFR

# comb_filter.h uses std::ofstream/std::queue without including <fstream>/<queue>
# (older OpenCV headers pulled them in); force-include them instead of patching sources.
RUN cmake -S . -B build -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_CXX_FLAGS="-include fstream -include queue" \
    && cmake --build build -j3

RUN useradd -m -u 1000 efr && mkdir -p /data && chown efr:efr /data
USER efr

CMD ["/EFR/docker/run_demo.sh"]
