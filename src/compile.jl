function compile(path="compiled";
        apps = ["romeo", "clearswi", "mcpc3ds", "makehomogeneous", "romeo_mask"],
        filter_stdlibs=true,
        precompile_execution_file=abspath(joinpath(@__DIR__, "..", "test", "clearswi_test.jl")),
        include_transitive_dependencies=false,
        # Halves sys.so. Not --strip-ir, which breaks the binaries. Segfaults on Julia 1.12.
        sysimage_build_args=`--strip-metadata`,
        cpu_target=app_cpu_target(),
        kw...)

    apppath = joinpath(dirname(@__DIR__), "App")
    executables=[c=>c for c in apps]
    create_app(apppath, path; executables, filter_stdlibs, precompile_execution_file, include_transitive_dependencies, sysimage_build_args, cpu_target, kw...)
    prefer_bundled_libraries(path)

    for app in apps
        test(path, app)
    end
    check_bundled_libraries_first(path, first(apps))

    copy_matlab(path)
    copy_documentation(path)

    printstyled("Success! $(uppercase.(apps)) compiled and tested!\n"; color=:green)
    @warn("Relocatability has to be tested manually!")
end

# Every x86_64 target adds a copy of the compiled code, and with it memory and time for the
# system image. The default list of PackageCompiler differs between its versions.
function app_cpu_target()
    Sys.ARCH === :x86_64 || return PackageCompiler.default_app_cpu_target()
    return "generic;sandybridge,-xsaveopt,clone_all;haswell,-rdrnd,base(1)"
end
