# Builds mritools as a statically compiled program with juliac.
#
#     julia juliac/build.jl [output directory]
#
# Needs Julia 1.13 or newer. It installs the juliac app in the version below
# (`pkg> app add JuliaC@<version>`, which puts `juliac` into ~/.julia/bin).
# JULIA_CPU_TARGET overrides the CPUs it compiles for. The result is a directory with bin/mritools,
# one link (a small launcher, on Windows) per command beside it, and the runtime
# libraries it loads, and nothing else: no sysimage, no LLVM, no compiler. Only the code that is reachable from the entry point is
# compiled, so a library that needs dynamic dispatch would fail the build
# rather than the program.

using Pkg, TOML

const HERE = @__DIR__
const OUT = abspath(length(ARGS) >= 1 ? ARGS[1] : joinpath(HERE, "..", "build", "mritools"))

VERSION >= v"1.13.0-" || error("juliac needs Julia 1.13 or newer, this is $VERSION")

# The juliac the bundle is built and tested with. Installed, or switched to, on
# every build, so that an older or newer juliac on the machine is not used.
const JULIAC_VERSION = v"0.3.15"
Pkg.Apps.add([Pkg.PackageSpec(name="JuliaC", version=JULIAC_VERSION)])
juliac = joinpath(DEPOT_PATH[1], "bin", Sys.iswindows() ? "juliac.bat" : "juliac")

# The static build and the PackageCompiler App ship the same library versions
const APP = joinpath(HERE, "..", "App", "Project.toml")
let app = TOML.parsefile(APP)["compat"], static = TOML.parsefile(joinpath(HERE, "Project.toml"))["compat"]
    for (pkg, pin) in static
        pkg in ("julia", "FFTW") && continue # FFTW is pinned for the internals mritools.jl replaces
        get(app, pkg, nothing) == pin || error("juliac/Project.toml pins $pkg $pin, App/Project.toml $(get(app, pkg, "nothing"))")
    end
end

Pkg.activate(HERE)
Pkg.instantiate()

# OUT is replaced, so it has to be new, empty or an earlier build
exe = Sys.iswindows() ? "mritools.exe" : "mritools"
if isdir(OUT) && !isempty(readdir(OUT)) && !isfile(joinpath(OUT, "bin", exe))
    error("$OUT is neither empty nor an earlier mritools build; give a new or empty directory")
end
rm(OUT; force=true, recursive=true)

# The CPUs to compile for. Without it juliac compiles for the CPU of the build
# machine, and the program stops at startup on a CPU that lacks one of its
# features. On x86 the code is there twice, and the program picks the version for
# the CPU it runs on: for every CPU, and with AVX2 and FMA (Haswell, 2013), which
# is about 10 % faster. Every Mac with Apple silicon runs code for the M1.
const CPU_TARGET = if !isempty(get(ENV, "JULIA_CPU_TARGET", ""))
    ENV["JULIA_CPU_TARGET"]
elseif Sys.ARCH === :x86_64
    "generic;haswell,-rdrnd,clone_all"
elseif Sys.isapple()
    "apple-m1"
else
    error("no CPU target known for $(Sys.ARCH), set JULIA_CPU_TARGET")
end
println("compiling for $CPU_TARGET")
# In a temporary directory, where the linker leaves an import library on Windows
juliac_cmd = `$juliac --output-exe mritools --trim=safe --experimental --bundle $OUT --project $HERE $(joinpath(HERE, "mritools.jl"))`
run(addenv(Cmd(juliac_cmd; dir=mktempdir()), "JULIA_CPU_TARGET" => CPU_TARGET))

# The bundle holds every runtime library of the Julia installation. mritools loads
# a dozen of them, measured with LD_DEBUG=libs on Linux and from the module list
# of the running process on Windows; the rest serve Pkg, the REPL and BLAS, whose
# initialisation mritools.jl turns off. Only the measured set is kept, and FFTW,
# which clearswi uses, from the artifacts. On Linux and Windows the executable and
# the libraries are then stripped of their debug information: Julia ships the
# libraries unstripped, and that is most of their size.
const RUNTIME_LIBRARIES = Sys.iswindows() ?
    ["libjulia", "libjulia-internal", "libstdc++-6", "libgcc_s_seh-1", "libwinpthread-1", "libz",
     "libzstd-1", "libatomic-1", "libopenlibm", VERSION < v"1.14-" ? "libpcre2-8" : "libpcre2-8-0", "libgmp-10"] :
    ["libjulia", "libjulia-internal", "libstdc++", "libgcc_s", "libunwind",
     "libz", "libzstd", "libatomic", "libopenlibm", "libpcre2-8", "libgmp", "libmpfr"]
library_name(f) = first(split(f, "."; limit=2)) # libfftw3.so.3, libfftw3.3.dylib
# On Windows the libraries are beside the executable
libroot = joinpath(OUT, Sys.iswindows() ? "bin" : "lib")
isdir(libroot) || error("no folder $libroot: the runtime libraries were not pruned")
for (root, _, files) in walkdir(libroot), f in files
    any(ext -> occursin(ext, f), (".so", ".dylib", ".dll")) || continue
    library_name(f) in RUNTIME_LIBRARIES || rm(joinpath(root, f))
end
kept = Set(library_name(f) for (_, _, files) in walkdir(libroot) for f in files)
issubset(RUNTIME_LIBRARIES, kept) || error("runtime libraries missing in $libroot: $(setdiff(RUNTIME_LIBRARIES, kept))")
# Of the artifacts only FFTW's is used; the certificates are not. Its libraries are
# libfftw3.so.3, libfftw3.3.dylib or libfftw3-3.dll, and the same with libfftw3f.
artifacts = joinpath(OUT, "share", "julia", "artifacts")
isdir(artifacts) || error("no artifacts folder in $OUT: the FFTW libraries are missing")
for artifact in readdir(artifacts)
    dir = joinpath(artifacts, artifact)
    libdir = joinpath(dir, Sys.iswindows() ? "bin" : "lib")
    if isdir(libdir) && any(f -> startswith(f, "libfftw3"), readdir(libdir))
        # the libraries and their licence (FFTW is GPL), not headers or build files
        for f in readdir(dir)
            f in (basename(libdir), "share") || rm(joinpath(dir, f); recursive=true)
        end
        for f in readdir(libdir)
            isdir(joinpath(libdir, f)) && rm(joinpath(libdir, f); recursive=true)
        end
    else
        rm(dir; recursive=true)
    end
end
length(readdir(artifacts)) == 1 || error("expected exactly the FFTW artifact in $artifacts, found $(readdir(artifacts))")
for f in readdir(joinpath(OUT, "share", "julia"))
    f == "artifacts" || rm(joinpath(OUT, "share", "julia", f); force=true, recursive=true)
end
# On Windows strip and the C compiler come from the MinGW that juliac links with
# (or JULIA_CC), found by asking JuliaC in its app environment.
const MINGW = if Sys.iswindows()
    env = joinpath(DEPOT_PATH[1], "environments", "apps", "JuliaC")
    query = `$(Base.julia_cmd()) --startup-file=no -e "using JuliaC; print(first(JuliaC.get_compiler_cmd().exec))"`
    cc = readchomp(addenv(query, "JULIA_LOAD_PATH" => env))
    path = isabspath(cc) ? cc : Sys.which(cc)
    path === nothing && error("the C compiler juliac uses, $cc, is not found")
    dirname(path)
end
# Not on macOS: there the debug information is not linked into the binaries, and
# strip would remove the global symbols Julia looks up in the executable at
# startup ("Image file failed consistency check") and void the signature juliac
# gave it.
strip_tool = Sys.iswindows() ? joinpath(MINGW, "strip.exe") : Sys.which("strip")
Sys.isapple() || (strip_tool !== nothing && isfile(strip_tool)) || error("strip is needed to remove the debug information, not found at $strip_tool")
if Sys.islinux()
    run(`$strip_tool $(joinpath(OUT, "bin", "mritools"))`)
    for dir in (joinpath(OUT, "lib"), artifacts), (root, _, files) in walkdir(dir), f in files
        path = joinpath(root, f)
        occursin(".so", f) && !islink(path) && open(io -> read(io, 4), path) == b"\x7fELF" && (chmod(path, 0o755); run(`$strip_tool --strip-unneeded $path`))
    end
    # As prefer_bundled_libraries in src/utility.jl: the libraries of the bundle are found
    # before those in LD_LIBRARY_PATH, a foreign libunwind above all. The program itself finds
    # libjulia the same way.
    prefer_bundled = """
        using Pkg
        Pkg.activate(; temp=true)
        Pkg.add(Pkg.PackageSpec(name="Patchelf_jll", version="0.19"))
        using Patchelf_jll
        for lib in ARGS
            rpath = readchomp(`\$(patchelf()) --print-rpath \$lib`)
            isempty(rpath) || run(`\$(patchelf()) --force-rpath --set-rpath \$rpath \$lib`)
        end
        """
    libjulia = [joinpath(root, f) for (root, _, files) in walkdir(joinpath(OUT, "lib")) for f in files
                if startswith(f, "libjulia") && !islink(joinpath(root, f))]
    isempty(libjulia) && error("no libjulia in $OUT")
    run(`$(Base.julia_cmd()) --startup-file=no -e $prefer_bundled $libjulia $(joinpath(OUT, "bin", "mritools"))`)
elseif Sys.iswindows()
    # only the debug information: the exported symbols of the executable stay
    for dir in (joinpath(OUT, "bin"), artifacts), (root, _, files) in walkdir(dir), f in files
        path = joinpath(root, f)
        any(ext -> endswith(f, ext), (".exe", ".dll")) && (chmod(path, 0o755); run(`$strip_tool --strip-debug $path`))
    end
end

# One name per command: the executable dispatches on the name it is invoked by,
# or on its first argument, which is what the Windows launcher passes.
const COMMANDS = ["romeo", "clearswi", "romeo_mask", "mcpc3ds", "makehomogeneous"]
if Sys.iswindows()
    launcher = joinpath(OUT, "bin", "launcher.exe")
    run(`$(joinpath(MINGW, "gcc.exe")) -O2 -s -municode -o $launcher $(joinpath(HERE, "launcher.c"))`)
    for command in COMMANDS
        cp(launcher, joinpath(OUT, "bin", command * ".exe"))
    end
    rm(launcher)
else
    for command in COMMANDS
        symlink(exe, joinpath(OUT, "bin", command))
    end
end

# The same documents and Matlab wrappers as the PackageCompiler bundle
const ROOT = joinpath(HERE, "..")
cp(joinpath(ROOT, "matlab"), joinpath(OUT, "matlab"))
cp(joinpath(ROOT, "documentation", "README.md"), joinpath(OUT, "README.md"))
cp(joinpath(ROOT, "LICENSE"), joinpath(OUT, "LICENSE"))
cp(joinpath(HERE, "THIRD_PARTY.md"), joinpath(OUT, "THIRD_PARTY.md"))
cp(normpath(joinpath(Sys.BINDIR, "..", "LICENSE.md")), joinpath(OUT, "LICENSE_Julia.md"))
Sys.isapple() && cp(joinpath(ROOT, "documentation", "README_macOS.txt"), joinpath(OUT, "README_macOS.txt"))

size_mb(dir) = round(sum(filesize(joinpath(r, f)) for (r, _, fs) in walkdir(dir) for f in fs if !islink(joinpath(r, f))) / 1e6; digits=1)
println("mritools built in $OUT: $(size_mb(OUT)) MB")
