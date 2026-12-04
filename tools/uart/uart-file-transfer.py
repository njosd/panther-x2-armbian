#!/usr/bin/env python3
"""Integrity-checked UART file transfer for Panther X2 (ASCII framing)."""
import argparse, base64, hashlib, os, re, sys
from pathlib import Path
import serial
CHUNK=48
MAX_SIZE=64*1024*1024
NAME_RE=re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]{0,127}$")
def readline(ser):
    raw=ser.readline()
    if not raw or not raw.endswith(b"\n"): raise TimeoutError("UART line timeout")
    return raw.rstrip(b"\r\n").decode("ascii")
def receive(a):
    out=Path(a.output).resolve(); out.mkdir(parents=True,exist_ok=True)
    with serial.Serial(a.port,a.baud,timeout=30,write_timeout=10,xonxoff=False,rtscts=False,dsrdtr=False) as ser:
        print("Waiting for BEGIN...",flush=True)
        while True:
            f=readline(ser).split()
            if len(f)==4 and f[0]=="BEGIN": break
        _,name,n_s,expected=f
        if not NAME_RE.fullmatch(name): ser.write(b"ERR NAME\n"); raise ValueError("unsafe filename")
        n=int(n_s)
        if not 0<=n<=MAX_SIZE or not re.fullmatch(r"[0-9a-f]{64}",expected):
            ser.write(b"ERR HEADER\n"); raise ValueError("invalid header")
        target=out/name; tmp=out/(name+".uart-part")
        if target.exists() or tmp.exists(): ser.write(b"ERR EXISTS\n"); raise FileExistsError(target)
        ser.write(b"READY\n"); h=hashlib.sha256(); count=0
        try:
            with open(tmp,"xb") as fp:
                while count<n:
                    line=readline(ser)
                    if not line.startswith("DATA "): raise ValueError("expected DATA")
                    block=base64.b64decode(line[5:],validate=True)
                    if not 0<len(block)<=CHUNK: raise ValueError("invalid chunk")
                    count+=len(block)
                    if count>n: raise ValueError("excess data")
                    fp.write(block); h.update(block); ser.write(b"ACK\n")
                if readline(ser)!="END": raise ValueError("missing END")
                fp.flush(); os.fsync(fp.fileno())
            actual=h.hexdigest()
            if count!=n or actual!=expected: raise ValueError("size/SHA256 mismatch")
            os.rename(tmp,target); ser.write(b"OK "+actual.encode()+b"\n")
            print(f"RECEIVED {target} bytes={count} sha256={actual}")
        except Exception:
            try: tmp.unlink()
            except FileNotFoundError: pass
            ser.write(b"ERR TRANSFER\n"); raise
    return 0
def send(a):
    src=Path(a.file); data=src.read_bytes()
    if len(data)>MAX_SIZE: raise ValueError("file exceeds 64 MiB")
    digest=hashlib.sha256(data).hexdigest()
    with serial.Serial(a.port,a.baud,timeout=30,write_timeout=10,xonxoff=False,rtscts=False,dsrdtr=False) as ser:
        ser.write(f"BEGIN {src.name} {len(data)} {digest}\n".encode("ascii"))
        if readline(ser)!="READY": raise RuntimeError("receiver not ready")
        for off in range(0,len(data),CHUNK):
            ser.write(b"DATA "+base64.b64encode(data[off:off+CHUNK])+b"\n")
            if readline(ser)!="ACK": raise RuntimeError(f"chunk rejected at {off}")
        ser.write(b"END\n"); result=readline(ser)
        if result!="OK "+digest: raise RuntimeError("verification failed: "+result)
    print(f"SENT {src} bytes={len(data)} sha256={digest}"); return 0
def main():
    p=argparse.ArgumentParser(description=__doc__); s=p.add_subparsers(dest="mode",required=True)
    for mode in ("send","receive"):
        q=s.add_parser(mode); q.add_argument("--port",required=True); q.add_argument("--baud",type=int,default=1500000)
        if mode=="send": q.add_argument("file")
        else: q.add_argument("--output",default="/evidence/uart")
    a=p.parse_args(); return send(a) if a.mode=="send" else receive(a)
if __name__=="__main__":
    try: raise SystemExit(main())
    except Exception as e: print(f"uart-file: {e}",file=sys.stderr); raise SystemExit(1)
