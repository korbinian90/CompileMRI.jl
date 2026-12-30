# Compares the compiled programs with the same package versions run in Julia.
#
#     julia --project=juliac juliac/compare.jl <bundle> [--command <name>] [--work <directory>]
#                                              [--cpu-target <target>] [--against <other bundle>]
#
# Every command line in CASES runs in the bundle, with one and with four threads, and
# in Julia, and the exit codes, the printed text and all written files have to be
# identical. The packages are used as they are, without the changes mritools.jl makes to
# them. One Julia process per command, started side by side. Julia compiles for the CPU
# target the bundle uses here, since the vector width and fused multiply-add change the
# last digits of the results.
#
# --against runs the lines marked with * in another bundle instead of Julia, one with an
# older version for example, and prints how large the differences are.

using MriResearchTools, ROMEO, CLEARSWI, QuantitativeSusceptibilityMappingTGV
const NIfTI = MriResearchTools.NIfTI

const ROOT = joinpath(@__DIR__, "..")

module Reference
using MriResearchTools, ROMEO, CLEARSWI
const SRC = joinpath(@__DIR__, "..", "App", "src")
include(joinpath(SRC, "Common.jl"))
include(joinpath(SRC, "Mcpc3ds.jl"))
include(joinpath(SRC, "HomogeneityCorrection.jl"))
include(joinpath(SRC, "ROMEO_mask.jl"))
const version = String(match(r"^version\s*=\s*\"([^\"]+)\""m, read(joinpath(SRC, "..", "Project.toml"), String)).captures[1])
const MAIN = Dict(
    "romeo" => unwrapping_main,
    "clearswi" => clearswi_main,
    "mcpc3ds" => Mcpc3dsApp.mcpc3ds_main,
    "makehomogeneous" => HomogeneityCorrection.makehomogeneous_main,
    "romeo_mask" => RomeoMasking.romeo_mask_main,
)
end

# One command line per line. @name is the input file name.nii of `write_inputs`, and
# "-o out" is added to a line without -o. Lines that start with * also run in `--against`.
# Lines that start with ! have to fail, all others have to succeed and write a file.
# Lines that start with ~ have to fail too, but the bundle may print less: the packages log
# an error before they fail, and a compiled program has no logging.
const PM = "-p @phase -m @mag -t [4,8,12]"
const CASES = Dict(
"romeo" => """
    * $PM
    * $PM -B
    * -p @phase1 -m @mag1
    -p @phase -t 4,8,12
    @phase -t 4:4:12 -k nomask
    $PM -k nomask -v
    $PM -k robustmask -u
    $PM -k qualitymask
    $PM -k qualitymask 0.4 -u
    $PM -k @mask -u -g
    $PM -k @mask_f32 --threshold 2
    $PM -w romeo2 -q
    $PM -w romeo4 -Q
    $PM -w romeo6 -qQ
    $PM -w bestpath
    $PM -w 1010 -i
    $PM -w 100011
    $PM -w @weights
    $PM -i -g
    $PM --template 2 -B B0map
    $PM --template 3 --temporal-uncertain-unwrapping
    $PM --temporal-uncertain-unwrapping 0.8
    $PM -s 5
    $PM -s 5 --merge-regions --correct-regions -v
    $PM --wrap-addition 0.5
    $PM -B --B0-phase-weighting phase_var
    $PM -B --B0-phase-weighting average
    $PM -B --B0-phase-weighting TEs
    $PM -B --B0-phase-weighting mag
    $PM -B --B0-phase-weighting simulated_mag
    -p @phase -t 4,8,12 -B
    $PM --phase-offset-correction --write-phase-offsets
    $PM --phase-offset-correction bipolar --write-phase-offsets -v
    $PM --phase-offset-correction off -B
    $PM --phase-offset-correction on --phase-offset-smoothing-sigma-mm [3,3,2]
    $PM --phase-offset-correction on --phase-offset-smoothing-sigma-mm [0,0,0]
    $PM -e 2
    $PM -e [1,3] -B
    $PM -e "[1, 2]"
    $PM -e : -N
    -p @phase2 -m @mag2 -t 4.5,9.5
    -p @phase2 -m @mag2 -t epi
    -p @phase2 -m @mag2 -t epi 5.3 -B
    -p @phase1 -m @mag1 -t 5 -B -v
    -p @phase1
    -p @phase_channels -m @mag_channels -t 4,8,12 --write-phase-offsets
    -p @phase_channels -t 4,8,12 -B
    -p @phase_i16 -m @mag_i16 -t 4,8,12
    -p @phase_nifti2 -m @mag_nifti2 -t 4,8,12 -B
    -p @phase_i16 -m @mag_i16 -t 4,8,12 --no-phase-rescale
    -p @phase_u16 -m @mag_u16 -t 4,8,12
    -p @phase_f64 -m @mag_f64 -t 4,8,12
    -p @phase_i32 -m @mag_u8 -t 4,8,12
    -p @phase_big_endian -m @mag_big_endian -t 4,8,12
    -p @phase_i16 -m @mag_i16 -t 4,8,12 --fix-ge-phase
    -p @phase.gz -m @mag.gz -t 4,8,12 -o out/result.nii.gz
    -p "../../../in/sub-01 phäse.nii" -m @mag -t "[4, 8, 12]" -o "out put/res.nii"
    -p ../../../in/pair.hdr -m @mag -t 4,8,12
    -p @phase -m @mag_nan -t 4,8,12
    $PM -o .
    --phase=../../../in/phase.nii --magn ../../../in/mag.nii --echo-times 4,8,12
    ! -p @phase -m @mag
    ! $PM -e 4
    ! $PM -e x
    ! $PM -k 0.3
    ! $PM -B --B0-phase-weighting nonsense
    ! $PM --phase-offset-correction nonsense
    ! -p @phase -m @mag -t 4,8
    ! -p @phase -m @mag1 -t 4,8,12
    ! -p @phase -m @mag -t 4,a,12
    ! -p @phase -k @mask_small -t 4,8,12
    ! -m @mag
    ! -p @missing
    ! -p @nifti2
    ! -p @truncated
    ! -p @text
    ! $PM --template x
    ! $PM --template 5
    --help
    --version
    <none>
    ! --no-such-option
    ! -p
    ! -x
    ! --phase-off on
    ! -N=1
    ! $PM extra
    """,
"clearswi" => """
    * $PM
    * -p @phase1 -m @mag1
    * $PM --unwrapping-algorithm romeo
    $PM -v
    $PM -s 1
    $PM -s 12
    $PM --unwrapping-algorithm laplacianslice
    $PM --filter-size [2.2,3.1,0]
    $PM --filter-size 5 5 3
    ! $PM --filter-size [0,0,0]
    $PM --filter-size [4,4,4] --unwrapping-algorithm romeo
    $PM --phase-scaling-type positive --phase-scaling-strength 3
    $PM --phase-scaling-type negative --phase-scaling-strength 4.5
    $PM --phase-scaling-type triangular
    $PM --phase-scaling-type negativetanh
    $PM --phase-scaling-type symmetrictanh --phase-scaling-strength 2.5
    $PM --phase-mask-relaxation balanced
    $PM --phase-mask-relaxation strong
    $PM --phase-mask-relaxation extentgated
    $PM --phase-mask-relaxation balanced --unwrapping-algorithm romeo --writesteps steps
    $PM --mag-combine average
    $PM --mag-combine echo 2
    $PM --mag-combine SE 10.5
    $PM --mag-combine SE 7 --mag-softplus-scaling off
    $PM --mag-sensitivity-correction off
    $PM --mag-sensitivity-correction off --mag-softplus-scaling off
    $PM --mag-sensitivity-correction @sensitivity
    $PM --mag-softplus-scaling off
    $PM --writesteps steps
    $PM --writesteps steps --unwrapping-algorithm laplacianslice --mag-combine echo 1
    $PM --qsm-mask @mask
    $PM --qsm
    $PM --qsm --writesteps steps -v
    $PM --qsm --qsm-mask @mask -e [1,2]
    -p @phase1 -m @mag1 -t 20 --qsm --writesteps steps
    -p @phase_i16 -m @mag_i16 -t 4,8,12 --qsm --phase-scaling-type positive
    -p @phase_nifti2 -m @mag_nifti2 -t 4,8,12
    -p @phase1 -m @mag1 --qsm
    $PM -e 2
    $PM -e [1,2]
    $PM -e [1,3] --unwrapping-algorithm romeo --writesteps steps
    $PM -N --no-phase-rescale
    -p @phase2 -m @mag2 -t 4.5,9.5
    -p @phase2 -m @mag2 -t epi
    -p @phase2 -m @mag2 -t epi 5.3
    -p @phase1 -m @mag1 -t 20 --writesteps steps
    -p @phase1 -m @mag1 --unwrapping-algorithm romeo
    -p @phase1 -m @mag1 --phase-mask-relaxation strong
    --qsm-input @qsm -m @mag -t 4,8,12 --filter-size [20,20,0] --phase-scaling-strength 0.04
    --qsm-input @qsm -m @mag1 --phase-scaling-type positive --writesteps steps
    --qsm-input @qsm -m @mag -t 4,8,12 -e [1,2] --qsm-mask @mask
    --qsm-input @qsm -m @mag -e 2 --phase-mask-relaxation balanced
    -p @phase_i16 -m @mag_i16 -t 4,8,12
    -p @phase_u16 -m @mag_u16 -t 4,8,12
    -p @phase_f64 -m @mag_f64 -t 4,8,12
    -p @phase_i32 -m @mag_u8 -t 4,8,12
    -p @phase_big_endian -m @mag_big_endian -t 4,8,12
    -p @phase_i16 -m @mag_i16 -t 4,8,12 --fix-ge-phase --writesteps steps
    -p @phase.gz -m @mag.gz -t 4,8,12 -o out/result.nii.gz
    -p "../../../in/sub-01 phäse.nii" -m @mag -t "[4, 8, 12]" -o "out put/res.nii"
    -p ../../../in/pair.hdr -m @mag -t 4,8,12
    -p @phase -m @mag_nan -t 4,8,12
    ! -p @phase -m @mag
    ! $PM -e 4
    ! $PM --mag-combine nonsense
    ! $PM --mag-combine SNR 3
    ! $PM --mag-combine SE x
    ! $PM --mag-combine echo 7
    ! $PM --mag-softplus-scaling 1
    ! $PM --mag-sensitivity-correction nonsense
    ! $PM --unwrapping-algorithm nonsense
    ! $PM --phase-scaling-type nonsense
    ! $PM --phase-scaling-strength x
    ! $PM --phase-mask-relaxation nonsense
    ! $PM --phase-mask-relaxation balanced --phase-scaling-type positive
    ~ $PM --filter-size [4,4]
    ! $PM -s 0
    $PM -s 99
    ! $PM -s x
    ! -p @phase
    ! -m @mag -t 4,8,12
    ! -p @missing -m @mag -t 4,8,12
    -p @phase1 -m @mag -t 4,8,12
    --help
    --version
    <none>
    ! --no-such-option
    ! --mag nonsense
    """,
"mcpc3ds" => """
    * $PM
    $PM --write-phase-offsets -v
    $PM -b --write-phase-offsets
    $PM -s [3,3,2]
    $PM -s [0,0,0]
    $PM -s 2.5 2.5 1.5
    $PM -N --no-phase-rescale
    -p @phase -t 4,8,12
    -p @phase2 -m @mag2 -t 4.5,9.5
    -p @phase_channels -m @mag_channels -t 4,8,12 --write-phase-offsets
    -p @phase_channels -t 4,8,12 -b
    -p @phase_i16 -m @mag_i16 -t 4,8,12
    -p @phase_nifti2 -m @mag_nifti2 -t 4,8,12
    -p @phase_u16 -m @mag_u16 -t 4,8,12
    -p @phase_f64 -m @mag_f64 -t 4,8,12
    -p @phase_big_endian -m @mag_big_endian -t 4,8,12
    -p @phase_i16 -m @mag_i16 -t 4,8,12 --fix-ge-phase
    -p @phase.gz -m @mag.gz -t 4,8,12
    $PM -o out/result.nii
    ! -p @phase2 -m @mag2 -t 4,8 -b
    ! -p @phase -m @mag
    ! -p @phase -m @mag -t 4,8
    ! -p @phase -m @mag -t 4,4,4
    ! -p @phase1 -m @mag1 -t 4
    ! -m @mag -t 4,8,12
    ! -p @missing -t 4,8,12
    ! $PM -s [3,3]
    ! $PM -s x
    --help
    --version
    <none>
    ! --no-such-option
    """,
"makehomogeneous" => """
    * -m @mag
    * -m @mag1
    -m @mag -v
    -m @mag -s 3
    -m @mag -s 3.5 -n 4
    -m @mag -n 20
    -m @mag -d Float64
    -m @mag -d Float32
    -m @mag_i16
    -m @mag_nifti2
    -m @mag_u16 -s 5
    -m @mag_u8
    -m @mag_f64 -d Float64
    -m @mag_big_endian
    ! -m @mag_channels
    -m @mag_unit_voxel
    -m @mag_nan
    -m @mag.gz -o out/result.nii.gz
    -m "../../../in/sub-01 phäse.nii" -o "out put/res.nii"
    ! -m @mag -d Float16
    ! -m @mag -d Int32
    ! -m @mag -d Bool
    ! -m @mag -d nonsense
    ! -m @mag -s x
    ! -m @mag -n 2.5
    ! -m @mag -n 0
    ! -m @missing
    ! -v
    --help
    --version
    <none>
    ! --no-such-option
    """,
"romeo_mask" => """
    * $PM
    * -p @phase1 -m @mag1
    -p @phase -t 1:3
    @phase -t 1:3
    -o out -t 1:3 @phase
    $PM -v
    $PM -f 0.3
    $PM -f 0.05 -q
    $PM -Q
    $PM -w romeo2
    $PM -w romeo4 -q
    $PM -w romeo6 -qQ
    $PM -w bestpath
    $PM -w 100011
    $PM -w @weights
    $PM -e 1
    $PM -e "[1, 2]"
    $PM --no-phase-rescale
    -p @phase2 -m @mag2 -t epi
    -p @phase1
    -p @phase_i16 -m @mag_i16 -t 4,8,12
    -p @phase_nifti2 -m @mag_nifti2 -t 4,8,12
    -p @phase_u16 -m @mag_u16 -t 4,8,12
    -p @phase_f64 -m @mag_f64 -t 4,8,12
    -p @phase_big_endian -m @mag_big_endian -t 4,8,12
    -p @phase_i16 -m @mag_i16 -t 4,8,12 --fix-ge-phase
    -p @phase.gz -m @mag.gz -t 4,8,12 -o out/result.nii.gz
    ! -p @phase -m @mag
    ! $PM -e 4
    ! $PM -f x
    ! $PM -w nonsense
    ! -p @missing
    ! -m @mag
    --help
    --version
    <none>
    ! --no-such-option
    """)

# The test data of the repository in other shapes, element types and file kinds
function write_inputs(dir)
    mkpath(dir)
    file(name) = joinpath(dir, name)
    data = joinpath(ROOT, "test", "data", "small")
    phase, hdr = MriResearchTools.loadnii(joinpath(data, "Phase.nii"))
    mag, _ = MriResearchTools.loadnii(joinpath(data, "Mag.nii"))
    phase, mag = phase[:,:,:,:,1], mag[:,:,:,:,1]
    # NIfTI.jl's own writer, so that the inputs do not depend on the code under test
    function write_nii(name, raw; slope=1, inter=0, pixdim=nothing)
        h = copy(hdr)
        h.scl_slope, h.scl_inter = slope, inter
        pixdim === nothing || (h.pixdim = (h.pixdim[1], pixdim..., h.pixdim[5:8]...))
        NIfTI.niwrite(file(name), NIfTI.NIVolume(h, raw))
    end
    write_nii("phase.nii", phase)
    write_nii("mag.nii", mag)
    write_nii("phase.nii.gz", phase)
    write_nii("mag.nii.gz", mag)
    write_nii("sub-01 phäse.nii", phase)
    write_nii("phase1.nii", phase[:,:,:,1])
    write_nii("mag1.nii", mag[:,:,:,1])
    for (name, raw) in (("phase_nifti2.nii", phase), ("mag_nifti2.nii", mag))
        NIfTI.niwrite(file(name), NIfTI.NIVolume(raw; nifti2=true, voxel_size=hdr.pixdim[2:4]))
    end
    write_nii("phase2.nii", phase[:,:,:,1:2])
    write_nii("mag2.nii", mag[:,:,:,1:2])
    # the scaled integers scanners write
    lo, hi = extrema(phase)
    stored = (phase .- lo) ./ (hi - lo) .* 4095
    m = mag ./ maximum(mag)
    write_nii("phase_i16.nii", round.(Int16, stored); slope=2, inter=-4096)
    write_nii("phase_u16.nii", round.(UInt16, stored .* 16))
    write_nii("phase_i32.nii", round.(Int32, stored .* 1000); slope=0.001f0)
    write_nii("phase_f64.nii", Float64.(phase))
    write_nii("mag_i16.nii", round.(Int16, m .* 4095))
    write_nii("mag_u16.nii", round.(UInt16, m .* 65535); slope=0.5, inter=10)
    write_nii("mag_u8.nii", round.(UInt8, m .* 255))
    write_nii("mag_f64.nii", Float64.(mag))
    write_nii("mag_unit_voxel.nii", mag; pixdim=(1, 1, 1))
    with_nan = copy(mag)
    with_nan[1:5,1:5,:,:] .= NaN
    write_nii("mag_nan.nii", with_nan)
    # two channels with different phase offsets
    write_nii("phase_channels.nii", cat(phase, rem2pi.(phase .+ 1f0, RoundNearest); dims=5))
    write_nii("mag_channels.nii", cat(mag, mag .* 0.5f0; dims=5))
    mask = m[:,:,:,1] .> 0.2
    write_nii("mask.nii", UInt8.(mask))
    write_nii("mask_f32.nii", Float32.(mask))
    write_nii("mask_small.nii", UInt8.(mask[1:20,:,:]))
    write_nii("sensitivity.nii", Float32[1 + 0.01f0 * (i + j) for i in axes(mag, 1), j in axes(mag, 2), k in axes(mag, 3)])
    write_nii("qsm.nii", phase[:,:,:,1] .* 0.05f0)
    write_nii("weights.nii", ROMEO.calculateweights(phase[:,:,:,1]))
    # both kinds of file NIfTI.jl does not write
    bytes = read(file("phase.nii"))
    header(magic) = (h = bytes[1:348]; h[345:348] = magic; h[109:112] .= 0x00; h)
    write(file("pair.hdr"), header(UInt8[0x6e, 0x69, 0x31, 0x00]))
    write(file("pair.img"), bytes[353:end])
    for (name, image) in ("phase_big_endian.nii" => phase, "mag_big_endian.nii" => mag)
        h = copy(hdr)
        h.vox_offset = 352
        open(file(name), "w") do io
            for i in 1:fieldcount(typeof(h)), x in getfield(h, i)
                write(io, hton(x))
            end
            write(io, UInt32(0), hton.(image))
        end
    end
    nifti2 = zeros(UInt8, 1000)
    nifti2[1:2] = [0x1c, 0x02]
    write(file("nifti2.nii"), nifti2)
    write(file("truncated.nii"), bytes[1:1000])
    write(file("text.nii"), "not an image\n"^100)
end

function parse_case(line)
    line = strip(line)
    default, less_text = startswith(line, "* "), startswith(line, "~ ")
    fails = less_text || startswith(line, "! ")
    args = Base.shell_split(default || fails ? line[3:end] : line)
    args == ["<none>"] && return (; line, default, fails, less_text, args=String[])
    args = map(args) do a
        startswith(a, '@') || return a
        name = a[2:end]
        "../../../in/" * (endswith(name, ".gz") ? name[1:end-3] * ".nii.gz" : name * ".nii")
    end
    "-o" in args || length(args) == 1 || append!(args, ["-o", "out"])
    return (; line, default, fails, less_text, args)
end

function run_bundle(bundle, command, args, dir, threads)
    exe = joinpath(bundle, "bin", command * (Sys.iswindows() ? ".exe" : ""))
    out, err = IOBuffer(), IOBuffer()
    cmd = addenv(Cmd(`$exe $args`; dir, ignorestatus=true), "JULIA_NUM_THREADS" => threads)
    process = run(pipeline(cmd; stdout=out, stderr=err))
    status = process.termsignal != 0 ? "signal $(process.termsignal)" : string(process.exitcode)
    return (; status, out=clean(String(take!(out))), err=clean(String(take!(err))))
end

# What the bundle prints for an exception, see mritools.jl
function message(e)
    e isa Union{ErrorException,ArgumentError,DimensionMismatch} && return "ERROR: $(e.msg)\n"
    e isa OutOfMemoryError && return "ERROR: not enough memory. See https://github.com/korbinian90/CompileMRI.jl#large-data\n"
    e isa SystemError && return "ERROR: $(e.prefix): $(Libc.strerror(e.errnum))\n"
    e isa MethodError && return "ERROR: unexpected MethodError in $(lstrip(string(nameof(typeof(e.f))), '#'))\n"
    return "ERROR: unexpected $(nameof(typeof(e)))\n"
end

function run_julia(command, args, dir)
    out, err = tempname(), tempname()
    status, thrown = "1", ""
    open(out, "w") do o
        open(err, "w") do e
            redirect_stdio(; stdout=o, stderr=e) do
                cd(dir) do
                    try
                        status = string(Base.invokelatest(Reference.MAIN[command], copy(args); Reference.version))
                    catch exception
                        thrown = message(exception)
                    end
                end
            end
        end
    end
    return (; status, out=clean(read(out, String)), err=clean(read(err, String) * thrown))
end

# Julia frames a warning and adds where it comes from, a compiled program does not.
# TGV QSM prints the number of threads, and its progress with the time that is left.
function clean(text)
    text = replace(replace(text, "\r\n" => "\n"), r"\rTGV iteration [^\r\n]*\n?" => "")
    text = replace(text, r"^Using \d+ CPU threads$"m => "Using CPU threads")
    lines = split(text, '\n')
    lines = filter(l -> !startswith(l, "└ @"), lines)
    return join((replace(l, r"^[┌│└] ?" => "") for l in lines), '\n')
end

files(dir) = sort([relpath(joinpath(r, f), dir) for (r, _, fs) in walkdir(dir) for f in fs])
is_nifti(f) = endswith(f, ".nii") || endswith(f, ".nii.gz")
record(f) = filter(l -> !startswith(l, "# written:"), readlines(f))

struct Difference
    file::String
    text::String
end

function compare_nifti(name, a, b)
    x, y = NIfTI.niread(a), NIfTI.niread(b)
    size(x) == size(y) || return Difference(name, "size $(size(x)) and $(size(y))")
    eltype(x.raw) == eltype(y.raw) || return Difference(name, "type $(eltype(x.raw)) and $(eltype(y.raw))")
    isequal(x.raw, y.raw) && return Difference(name, "same voxels, different header")
    d = abs.(Float64.(x.raw) .- Float64.(y.raw))
    finite = filter(isfinite, d)
    values = filter(isfinite, Float64.(y.raw))
    nonfinite = count(i -> isfinite(x.raw[i]) != isfinite(y.raw[i]), eachindex(d))
    largest = isempty(finite) ? 0.0 : maximum(finite)
    range = isempty(values) ? 0.0 : maximum(values) - minimum(values)
    short(v) = string(round(v; sigdigits=3))
    return Difference(name, "$(count(!iszero, finite)) of $(length(d)) voxels differ, largest $(short(largest)), mean $(short(sum(finite; init=0.0) / max(1, length(finite)))), range of the image $(short(range))" *
        (nonfinite == 0 ? "" : ", $nonfinite finite in only one"))
end

# Every difference between two runs, and the number of files with identical content
function compare_runs(a, b, dir_a, dir_b)
    found = Difference[]
    a.status == b.status || push!(found, Difference("exit code", "$(a.status) and $(b.status)"))
    a.out == b.out || push!(found, Difference("stdout", repr(first(a.out, 300)) * " and " * repr(first(b.out, 300))))
    a.err == b.err || push!(found, Difference("stderr", repr(first(a.err, 300)) * " and " * repr(first(b.err, 300))))
    fa, fb = files(dir_a), files(dir_b)
    fa == fb || push!(found, Difference("files", "only in the first: $(setdiff(fa, fb)), only in the second: $(setdiff(fb, fa))"))
    same = 0
    for f in intersect(fa, fb)
        pa, pb = joinpath(dir_a, f), joinpath(dir_b, f)
        if is_nifti(f)
            # compressed files are compared by content
            read_all(p) = endswith(p, ".gz") ? read(NIfTI.niopen(open(p))) : read(p)
            read_all(pa) == read_all(pb) ? (same += 1) : push!(found, compare_nifti(f, pa, pb))
        else
            ra, rb = record(pa), record(pb)
            i = findfirst(i -> get(ra, i, "") != get(rb, i, ""), 1:max(length(ra), length(rb)))
            i === nothing ? (same += 1) : push!(found, Difference(f, "line $i: " * repr(get(ra, i, "")) * " and " * repr(get(rb, i, ""))))
        end
    end
    return found, same
end

# A line that fails in both would otherwise count as identical
function check_reference(case, reference, dir)
    failed = reference.status != "0"
    failed == case.fails || return [Difference("reference", failed ? "failed: " * repr(last(reference.err, 300)) : "did not fail")]
    writes = !failed && length(case.args) > 1
    return writes && isempty(files(dir)) ? [Difference("reference", "wrote no file")] : Difference[]
end

function compare_command(command, bundle, work, against)
    cases = [parse_case(l) for l in split(CASES[command], '\n') if !isempty(strip(l))]
    against === nothing || filter!(c -> c.default, cases)
    ran = identical = 0
    seconds = [0.0, 0.0]
    differing = 0
    for (i, case) in enumerate(cases)
        folder(kind) = mkpath(joinpath(work, command, kind, string(i; pad=2)))
        reference_dir = folder(against === nothing ? "julia" : "other")
        seconds[1] += @elapsed reference = against === nothing ? run_julia(command, case.args, reference_dir) : run_bundle(against, command, case.args, reference_dir, 1)
        wrong = check_reference(case, reference, reference_dir)
        for threads in (against === nothing ? (1, 4) : (1,))
            dir = folder("bundle$threads")
            seconds[2] += @elapsed result = run_bundle(bundle, command, case.args, dir, threads)
            ran += 1
            differences, same = compare_runs(result, reference, dir, reference_dir)
            identical += same
            if case.less_text && !isempty(result.err) && endswith(reference.err, result.err)
                filter!(d -> d.file != "stderr", differences)
            end
            append!(differences, wrong)
            isempty(differences) && continue
            differing += 1
            println("$command $(case.line)", threads == 1 ? "" : "   [$threads threads]")
            foreach(d -> println("    ", d.file, ": ", d.text), differences)
        end
    end
    println("$command: $(length(cases)) command lines, $ran runs of the bundle, $identical files identical, $differing runs differ ",
        "($(round(Int, seconds[1])) s reference, $(round(Int, seconds[2])) s bundle)")
    # a comparison with another version is a measurement, not a test
    return against !== nothing || differing == 0
end

function option(name, default)
    i = findfirst(==(name), ARGS)
    i === nothing && return default
    i < length(ARGS) || error("$name needs a value")
    return ARGS[i + 1]
end

function main()
    isempty(ARGS) && error("usage: compare.jl <bundle> [--command <name>] [--work <directory>] [--cpu-target <target>] [--against <other bundle>]")
    bundle = abspath(ARGS[1])
    isdir(joinpath(bundle, "bin")) || error("no bundle in $bundle")
    work = abspath(option("--work", joinpath(tempdir(), "mritools_compare_$(getpid())")))
    against = option("--against", nothing)
    against === nothing || (against = abspath(against))
    against === nothing || isdir(joinpath(against, "bin")) || error("no bundle in $against")
    command = option("--command", nothing)
    if "--child" in ARGS
        exit(compare_command(command, bundle, work, against) ? 0 : 1)
    end
    ispath(work) && error("$work exists already")
    write_inputs(joinpath(work, "in"))
    target = option("--cpu-target", Sys.ARCH === :x86_64 ? "haswell,-rdrnd" : "apple-m1")
    println("reference: ", against === nothing ? "Julia $VERSION for $target" : against)
    julia = `$(Base.julia_cmd(; cpu_target=target)) --startup-file=no --threads=1 --project=$(Base.active_project())`
    names = command === nothing ? ["clearswi", "romeo", "romeo_mask", "mcpc3ds", "makehomogeneous"] : [command]
    ok = asyncmap(names) do name
        args = [bundle, "--child", "--command", name, "--work", work]
        against === nothing || append!(args, ["--against", against])
        text = IOBuffer()
        child = run(pipeline(ignorestatus(`$julia $(@__FILE__) $args`); stdout=text, stderr=text))
        print(String(take!(text)))
        success(child)
    end
    all(ok) || exit(1)
end

main()
