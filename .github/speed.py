# Temporary: run time of the commands in several bundles
import struct, subprocess, sys, time, os
def tile(src, dst, k):
    b = open(src, 'rb').read()
    nx, ny, nz, ne = struct.unpack('<4h', b[42:50])
    off = int(struct.unpack('<f', b[108:112])[0])
    v = nx*ny*4
    out = bytearray()
    for e in range(ne):
        slices = []
        for z in range(nz):
            s = b[off + (e*nz + z)*v:off + (e*nz + z + 1)*v]
            rows = b''.join(s[y*nx*4:(y+1)*nx*4]*k for y in range(ny))
            slices.append(rows*k)
        out += b''.join(slices)*2
    h = bytearray(b[:off]); struct.pack_into('<4h', h, 42, nx*k, ny*k, nz*2, ne)
    open(dst, 'wb').write(bytes(h) + bytes(out))
tile('test/data/small/Phase.nii', 'P.nii', 5); tile('test/data/small/Mag.nii', 'M.nii', 5)
print('size', os.path.getsize('P.nii'))
names = sys.argv[1:]
cmds = {'romeo': '-p P.nii -m M.nii -t 4,8,12 -B', 'clearswi': '-p P.nii -m M.nii -t 4,8,12',
        'mcpc3ds': '-p P.nii -m M.nii -t 4,8,12', 'makehomogeneous': '-m M.nii', 'romeo_mask': '-p P.nii -m M.nii -t 4,8,12'}
best = {}
for threads in ('1', '4'):
    for rep in range(3):
        for n in names:
            for c, a in cmds.items():
                t = time.time()
                r = subprocess.run([f'{n}/bin/{c}', *a.split(), '-o', f'out/{n}/{c}{threads}'], env={**os.environ, 'JULIA_NUM_THREADS': threads}, capture_output=True)
                d = time.time() - t if r.returncode == 0 else float('nan')
                if r.returncode and rep == 0: print(n, c, r.returncode, r.stderr[-300:])
                best[n, c, threads] = min(best.get((n, c, threads), 1e9), d)
for threads in ('1', '4'):
    print('threads', threads, *cmds, sep='\t')
    for n in names: print(n.ljust(16), *(f'{best[n, c, threads]:.2f}' for c in cmds), sep='\t')
for n in names:
    t = min((lambda s: (subprocess.run([f'{n}/bin/romeo', '--version'], capture_output=True), time.time() - s)[1])(time.time()) for _ in range(5))
    print(n, 'romeo --version', round(t, 3))
