# Temporary: type reductions in copies of the packages, for measurement only.
import sys

def patch(path, subs):
    s = open(path, encoding='utf-8').read()
    for a, b, n in subs:
        assert s.count(a) == n, (path, a, s.count(a))
        s = s.replace(a, b)
    open(path, 'w', encoding='utf-8', newline='\n').write(s)

name, root = sys.argv[1:]
if name == 'CLEARSWI':  # one type each for echo times, scaling strength and QSM mask
    patch(root + '/src/cli.jl', [
        ("function _clearswi(opts, mag, phase, hdr, TEs, phase_options",
         "_clearswi(opts, mag, phase, hdr, TEs::Vector{Int}, rest...) = _clearswi(opts, mag, phase, hdr, Float64.(TEs), rest...)\n"
         "function _clearswi(opts, mag, phase, hdr, TEs, phase_options", 1),
        ("return _swiphase(opts, data, o, parse(Float32, opts.phase_scaling_strength))",
         "return _swiphase(opts, data, o, parse(Float64, opts.phase_scaling_strength))", 1),
        ("    return _swiphase(opts, data, o, strength)\nend", "    return _swiphase(opts, data, o, Float64(strength))\nend", 1),
        ("PhaseOptions(o::PhaseSettings, strength, qsm_mask) = PhaseOptions(",
         "PhaseOptions(o::PhaseSettings, strength, qsm_mask) = PhaseOptions{Vector{Float64},typeof(strength),Union{Nothing,BitArray{3}}}(", 1),
    ])
elif name == 'ROMEO':  # one type for echo times
    patch(root + '/ext/RomeoApp/caller.jl', [
        ("hdr, opts.TEs)", "hdr, Float64.(opts.TEs))", 2),
        ("TEs = getTEs(opts, neco, collect(1:neco))", "TEs = Float64.(getTEs(opts, neco, collect(1:neco)))", 1),
    ])
elif name == 'MriResearchTools':  # the default output type without the chain over all types
    patch(root + '/src/niftihandling.jl', [
        ("header=nothing, datatype=default_output_type(eltype(image)), kwargs...)\n    dir", "header=nothing, datatype=missing, kwargs...)\n    dir", 1),
        ("NIVolume(to_output_type(image, datatype); kwargs...)",
         "NIVolume(to_output_type(image, datatype === missing ? default_output_type(eltype(image)) : datatype); kwargs...)", 1),
        ("        _write_as(filepath, header, image, datatype)\n",
         "        if datatype === missing\n            _niwrite(filepath, header, to_output_type(image, default_output_type(eltype(image))))\n"
         "        else\n            _write_as(filepath, header, image, datatype)\n        end\n", 1),
    ])
