// dump_libg.js — runs inside Hay Day via Frida Gadget (127.0.0.1:27042).
// Polls /proc/self/maps until libg.so is mapped (i.e., after System.loadLibrary("g")
// and its DT_INIT unpacker have run), then ships every mapped region of the file
// back to the host as binary messages for splicing into a clean ELF.
'use strict';

function readMaps() {
    try {
        var f = new File('/proc/self/maps', 'r');
        var t = f.readAllText();
        f.close();
        return t;
    } catch (e) {
        return null;
    }
}

function findLibgRegions(text) {
    // returns [{start, end, perms, fileoff}] for lines whose path ends with /libg.so
    var out = [];
    if (!text) return out;
    var lines = text.split('\n');
    for (var i = 0; i < lines.length; i++) {
        var line = lines[i];
        var m = line.match(/^([0-9a-f]+)-([0-9a-f]+)\s+(\S{4})\s+([0-9a-f]+)/);
        if (!m) continue;
        var pathPart = line.substring(line.indexOf(m[1]) + 60).trim();
        // safer: take everything after the 5th column
        var cols = line.trim().split(/\s+/);
        if (cols.length < 5) continue;
        var path = cols[cols.length - 1];
        if (!/\/libg\.so$/.test(path)) continue;
        out.push({
            start: parseInt(m[1], 16),
            end: parseInt(m[2], 16),
            perms: m[3],
            fileoff: parseInt(m[4], 16)
        });
    }
    return out;
}

// Entropy gate: dlopen maps libg.so BEFORE DT_INIT decrypts it. On-disk PH[1]
// is encrypted (entropy ~7.5+); after DT_INIT the same bytes are ARM64 code
// (entropy < ~7.2). Only dump once the fileoff-0 region reads as decrypted.
function entropyOf(addr, len) {
    try {
        var b = new Uint8Array(Memory.readByteArray(ptr(addr), len));
        var freq = {};
        for (var i = 0; i < b.length; i++) { freq[b[i]] = (freq[b[i]] || 0) + 1; }
        var ent = 0, n = b.length;
        for (var k in freq) {
            var p = freq[k] / n;
            ent -= p * Math.log(p) / Math.LN2;
        }
        return ent;
    } catch (e) { return -1; }
}

function firstRegionFileoff0(regions) {
    for (var i = 0; i < regions.length; i++) {
        if (regions[i].fileoff === 0) return regions[i];
    }
    return null;
}

var deadline = Date.now() + 180000; // up to 3 min for libg.so to appear
var lastEntLog = 0;
var timer = setInterval(function () {
    var text = readMaps();
    var regions = findLibgRegions(text);
    if (regions.length > 0) {
        var r0 = firstRegionFileoff0(regions);
        if (!r0) { clearInterval(timer); dumpAll(regions, text); return; }
        var ent = entropyOf(r0.start, 8192);
        if (ent < 7.3) {
            // decrypted — small settle delay so DT_INIT fully finishes, then dump
            send({ kind: 'info', msg: 'libg.so decrypted (PH[1] head entropy=' + ent.toFixed(3) + '), settling 3s before dump' });
            clearInterval(timer);
            setTimeout(function () { dumpAll(regions, readMaps() || text); }, 3000);
        } else if (Date.now() - lastEntLog > 5000) {
            lastEntLog = Date.now();
            send({ kind: 'info', msg: 'libg.so mapped but still encrypted (head entropy=' + ent.toFixed(3) + '), waiting for DT_INIT...' });
        }
    } else if (Date.now() > deadline) {
        send({ kind: 'error', msg: 'libg.so never appeared in maps' });
        var t2 = readMaps();
        // ship the whole maps for debugging
        send({ kind: 'maps-debug', data: t2 || '' });
    }
}, 500);

function dumpAll(regions, mapsText) {
    // load base: region whose file offset is 0 corresponds to ELF vaddr 0 (PH[1])
    var loadBase = null;
    for (var i = 0; i < regions.length; i++) {
        if (regions[i].fileoff === 0) { loadBase = regions[i].start; break; }
    }
    if (loadBase === null) {
        // fallback: assume first region is vaddr 0
        loadBase = regions[0].start;
    }
    send({ kind: 'info', msg: 'libg.so found, loadBase=0x' + loadBase.toString(16), nregions: regions.length });

    var idx = 0;
    (function next() {
        if (idx >= regions.length) {
            send({ kind: 'done', loadbase: '0x' + loadBase.toString(16) });
            return;
        }
        var r = regions[idx];
        var size = r.end - r.start;
        try {
            var bytes = Memory.readByteArray(ptr(r.start), size);
            send({
                kind: 'region',
                idx: idx,
                vstart: (r.start - loadBase).toString(16),
                fileoff: r.fileoff.toString(16),
                perms: r.perms,
                size: size
            }, bytes);
        } catch (e) {
            send({ kind: 'region-error', idx: idx, msg: e.toString() });
        }
        idx++;
        // yield to the event loop between big reads
        setTimeout(next, 50);
    })();
}
