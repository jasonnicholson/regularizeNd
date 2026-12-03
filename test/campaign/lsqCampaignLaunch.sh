#!/bin/bash
# Usage: lsqCampaignLaunch.sh FIRST LAST OUTDIR [WORKERS=6] [CHUNK=500]
# Runs the randomized campaign of docs/lsqConstrained_spec.md on seeds FIRST..LAST: splits them into chunks and runs
# the chunks on WORKERS single-threaded MATLAB processes. Restartable: a chunk whose chunk_<a>_<b>.mat exists is
# skipped. Summarize with lsqCampaignSummarize(OUTDIR); rebuild a failing seed with lsqCampaignReproduce(seed).
#
# Copyright (c) 2016-2026 Jason Nicholson
# Licensed under the MIT License
# See LICENSE file in project root
HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
FIRST=$1; LAST=$2; OUT=$3; WORKERS=${4:-6}; CHUNK=${5:-500}
mkdir -p "$OUT"
for w in $(seq 0 $((WORKERS-1))); do
  matlab -batch "run('$REPO/setupRegularizeNdProjectPath.m'); addpath('$HERE', '$REPO/test'); lsqCampaignWorker($FIRST, $LAST, '$OUT', $w, $WORKERS, $CHUNK)" > "$OUT/worker_$w.log" 2>&1 &
done
wait
