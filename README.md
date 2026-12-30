# CompileMRI - mritools

> **Research use only. Not a medical device. Not intended for diagnosis, treatment or clinical decisions.**

[![Build Status](https://github.com/korbinian90/CompileMRI.jl/workflows/CI/badge.svg)](https://github.com/korbinian90/CompileMRI.jl/actions)

## [Download executables for ROMEO, CLEAR-SWI and MCPC-3D-S (Linux, Windows and macOS)](https://github.com/korbinian90/CompileMRI.jl/releases)

*Note for macOS:* The programs need macOS 15 and are not signed with an Apple developer certificate. `README_macOS.txt` in the archive describes how to install them.

## Large data

The programs read all images into memory with 4 bytes per value, which is twice the size of a
file with 16-bit integers. `mcpc3ds` with many channels can need more memory than the computer
has. In Julia, MriResearchTools leaves the data on disk (uncompressed files only):

```julia
using MriResearchTools # install with: ] add MriResearchTools

phase = readphase("Phase.nii"; mmap=true) # x, y, z, echoes, channels
mag = readmag("Mag.nii"; mmap=true)
po = write_emptynii((size(phase)[1:3]..., size(phase, 5)), "phase_offset.nii")
combined = mcpc3ds(phase, mag; TEs=[4, 8, 12], po)
savenii(combined.phase, "combined_phase.nii"; header=header(phase))
savenii(combined.mag, "combined_mag.nii"; header=header(mag))
```

The combined images are still computed in memory.

## Compile ROMEO and CLEAR-SWI

1. Install Julia

   Please install Julia using the binaries from this page https://julialang.org. (Julia 1.10 is recommended, newer versions might error)

2. Install CompileMRI (For julia 1.9 see below)

   Start Julia (Type julia in the command line or start the installed Julia executable)

   Type the following in the Julia REPL:

   ```julia
   julia> ] # Be sure to type the closing bracket via the keyboard
   # Enters the Julia package manager

   # optional: activate a local julia project in the current folder
   (@v1.10) pkg> activate . 

   (compile) pkg> dev https://github.com/korbinian90/CompileMRI.jl
   # All dependencies are installed automatically
   (compile) pkg> build CompileMRI
   ```

3. Create a command line executable

   ```julia
   julia> using CompileMRI
   julia> compile("/tmp/compiled")
   ```

   If the folder to output the binary (here `/tmp/compiled`) already exists, the additional keyword argument `force=true` is required:

   ```julia
   julia> compile("/tmp/compiled"; force=true)
   ```

## The released programs: static compilation with juliac

From 5.0.0 on the released programs are built with `juliac`, the static compiler of Julia
1.13. It compiles only the code the programs can reach and leaves out the Julia
compiler, LLVM and the system image, so the result is a small directory that
starts instantly. juliac compiles one entry point per executable, so the bundle
is one `mritools` executable that dispatches on the name it is invoked by, with
`bin/romeo`, `bin/clearswi` and the others links to it; `mritools romeo ...` does
the same. The code the programs share is compiled once.

Measured on Linux x64, on the same machine, with one thread:

| | PackageCompiler bundle (v4.11.0) | PackageCompiler bundle (5.0.0) | juliac bundle (5.0.0) |
|---|---|---|---|
| installed size | 605 MB | 996 MB | 63 MB |
| download (.tar.xz) | 107 MB | 136 MB | 12 MB |
| `romeo --version` | 0.41 s | 0.34 s | 0.02 s |
| `romeo -B`, 255x255x82, 3 echoes | 18.8 s | 5.5 s | 4.5 s |
| `clearswi`, same data | 11.6 s | 10.3 s | 8.5 s |

The program contains its code twice, for every x86-64 CPU and for CPUs with AVX2 and FMA,
which is about 10 % faster, and picks one when it starts. On Linux it needs glibc 2.17, on
macOS version 15, as the PackageCompiler bundle does.

`juliac/compare.jl` runs 276 command lines of the five commands, with several options, echo
numbers, NIfTI types and wrong arguments, in the bundle and in Julia 1.13 with the same package
versions. Exit codes, printed text and files have to be identical, with one and with four
threads. The `juliac` workflow runs it on all four platforms. Against the 5.0.0 PackageCompiler
bundle and v4.11.0 the default options of romeo, clearswi, makehomogeneous and romeo_mask give the same
voxel data; the MCPC-3D-S phase of mcpc3ds and `romeo -B` differs by at most 5e-7 rad.

```bash
julia +1.13 juliac/build.jl build/mritools
build/mritools/bin/romeo phase.nii -m mag.nii -t "[4,8,12]" -o out
build/mritools/bin/mritools clearswi --help
```

`build.jl` installs the `juliac` app on first use. It needs the versions pinned in
`juliac/Project.toml`, the first whose code compiles statically: ROMEO 2,
MriResearchTools 4 with its own command line parser in place of ArgParse and NIfTI
readers and a writer of fixed type, CLEARSWI 1.9, and QuantitativeSusceptibilityMappingTGV
0.5.6 for `clearswi --qsm`. `build.jl` checks that
`App/Project.toml` pins the same versions. The `juliac`
workflow builds the archives for Linux, Windows and both kinds of Mac, with the names
and folders of the release archives. On Windows each command is a small launcher
that runs the one executable. When a release is published, the workflow attaches the archives
to it after the comparison has passed on all platforms.

Both bundles, from 5.0.0 on, read the inputs into memory as Float32 whatever their type on
disk (`--no-mmap` has no effect): MriResearchTools 4 reads NIfTI this way so that the code
compiles statically. NIfTI-2 files are read from 5.1.0 on, the output is NIfTI-1.

What the juliac bundle does not do, unlike the bundle that `compile` above makes:

- Stack traces and logged errors. An error prints its message, which is enough for the
  errors the programs raise themselves. For the others it prints the kind of error.
- Julia options after `--julia-args`, which the PackageCompiler programs take. The number of
  threads is set with `JULIA_NUM_THREADS` in both.

## Which library versions a release contains

The compiled `mritools` bundle is a snapshot, not a rolling build. `App/Project.toml`
pins the libraries with exact (`=`) version bounds, so the binaries contain those
versions and nothing newer, whatever has been released in the meantime:

| Library | Pinned in `App/Project.toml` |
|---|---|
| `MriResearchTools` | `= 4.1.0` |
| `ROMEO` | `= 2.0.1` |
| `CLEARSWI` | `= 1.9.1` |
| `QuantitativeSusceptibilityMappingTGV` | `= 0.5.6` |

Exact pins are the right thing for a reproducible binary, but nothing moves them:
a release of `MriResearchTools`, `ROMEO` or `CLEARSWI` produces no signal here, so
the pins only advance when someone remembers. Bump the pins here and re-release
when picking up upstream fixes, and check this table before reporting a binary
bug upstream.

### Update to newest version

Since I'm using unregistered packages in dev mode, it is tricky to get updates to packages.
Easiest is to remove the folder `user/.julia/dev/CompileMRI` and start over at step 2.

## Known problems

### Workaround for Permission Denied Error

```bash
ERROR: SystemError: opening file "/<path>/RomeoApp/<subfolder>/Project.toml"
```

If the compilation fails because of missing permissions, the `RomeoApp` folder needs write permission. In that case, changing the permission with

```bash
chmod 777 /<path>/RomeoApp/<subfolder>
```

and rerunning the command with

```julia
julia> compile("/tmp/compiled"; force=true)
```

should work.

## Installing CompileMRI version for Julia 1.9

```julia
julia> ] # Be sure to type the closing bracket via the keyboard
# Enters the Julia package manager

# optional: activate a local julia project in the current folder
(@v1.10) pkg> activate . 

(compile) pkg> dev https://github.com/korbinian90/CompileMRI.jl
```

Manually navigate to `~/.julia/dev/CompileMRI` in a system shell and checkout last julia 1.9 compatible version:

```bash
   git checkout v1.9
```

Continue in julia REPL

```julia
(compile) pkg> build CompileMRI
```
