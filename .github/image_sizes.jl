# Native code size per package and function in the running system image.
# Size of a function: distance to the next function start.
const ptrs = Dict{UInt,Any}()
let visited = Base.IdSet{Any}(), seen = Base.IdSet{Any}()
    function add(m::Method)
        m in seen && return
        push!(seen, m)
        for mi in Base.specializations(m)
            mi === nothing && continue
            isdefined(mi, :cache) || continue
            ci = mi.cache
            while true
                for f in (:specptr, :invoke)
                    p = UInt(getfield(ci, f))
                    p == 0 || haskey(ptrs, p) || (ptrs[p] = mi)
                end
                isdefined(ci, :next) || break
                ci = ci.next
            end
        end
    end
    function walk(m::Module)
        m in visited && return
        push!(visited, m)
        for n in names(m; all=true, imported=true)
            isdefined(m, n) || continue
            v = getfield(m, n)
            if v isa Module
                walk(v)
            elseif v isa Function || v isa Type
                foreach(add, try methods(v) catch; Method[] end)
            end
        end
    end
    foreach(walk, Base.loaded_modules_array()); walk(Main); walk(Core)
    foreach(add, methods(Core.kwcall))
end
img = unsafe_string(Base.JLOptions().image_file)
ranges = Tuple{UInt,UInt}[]
if Sys.islinux()
    for l in eachline("/proc/self/maps")
        endswith(l, basename(img)) && occursin(" r-x", l) || continue
        a, b = split(first(split(l)), '-'); push!(ranges, (parse(UInt, a; base=16), parse(UInt, b; base=16)))
    end
end
base = UInt(0); nmsize = Dict{UInt,Int}(); nmname = Dict{UInt,String}()
if Sys.islinux()
    for l in eachline("/proc/self/maps")
        f = split(l)
        endswith(l, basename(img)) && f[3] == "00000000" && (global base = parse(UInt, first(split(f[1], '-')); base=16); break)
    end
    for l in eachline(`nm -S --defined-only $img`)
        f = split(l)
        length(f) == 4 && f[3] in ("t", "T") || continue
        a = parse(UInt, f[1]; base=16) + base
        nmsize[a] = parse(Int, f[2]; base=16); nmname[a] = f[4]
    end
end
println("symbols: ", length(nmsize), "   MB in symbols: ", round(sum(values(nmsize); init=0)/1e6; digits=1))
inimg(p) = isempty(ranges) || any(r -> r[1] <= p < r[2], ranges)
ps = sort!(filter(inimg, collect(keys(ptrs))))
println("functions with a method instance: ", length(ps), "   executable MB: ", round(sum(r -> r[2]-r[1], ranges; init=0)/1e6; digits=1))
bymod = Dict{String,Vector{Int}}(); byfun = Dict{String,Vector{Int}}(); byarg = Dict{String,Vector{Int}}()
bump(d, k, s) = (v = get!(d, k, [0,0]); v[1] += 1; v[2] += s)
pkgs = Set(["CLEARSWI","MriResearchTools","ROMEO","QuantitativeSusceptibilityMappingTGV","App","NIfTI","ArgParse","LLVM","KernelAbstractions","ImageFiltering","FFTW","StatsBase","StaticArrays","Printf"])
total = 0
for i in 1:length(ps)-1
    s = get(nmsize, ps[i], Int(ps[i+1] - ps[i])); s > 5_000_000 && continue
    global total += s
    mi = ptrs[ps[i]]; root = string(nameof(Base.moduleroot(mi.def.module)))
    bump(bymod, root, s); bump(byfun, string(root, ".", mi.def.name), s)
    if root == "Base"  # which array types the generic code was compiled for
        t = string(mi.specTypes)
        k = occursin("BitArray", t) ? "BitArray" : occursin("Broadcast", t) ? "Broadcasted" : occursin(r"SubArray", t) ? "SubArray" : occursin(r"Array\{Float|Array\{U?Int", t) ? "numeric Array" : "other"
        bump(byarg, k, s)
    end
end
show_top(title, d, n) = (println(title); for (k, v) in first(sort!(collect(d); by=x -> -x[2][2]), n); println("  ", rpad(first(k, 60), 62), lpad(v[1], 7), lpad(round(v[2]/1e6; digits=2), 9), " MB"); end)
println("total attributed MB: ", round(total/1e6; digits=1))
show_top("SIZES by package", bymod, 25)
show_top("SIZES Base by argument kind", byarg, 6)
show_top("SIZES by function", byfun, 60)

rest = Dict{String,Vector{Int}}()
for (a, n) in nmname
    haskey(ptrs, a) || bump(rest, replace(n, r"_\d+(\.clone.*)?$" => ""), nmsize[a])
end
isempty(rest) || show_top("SIZES of symbols without an instance", rest, 25)
