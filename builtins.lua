Builtins = {}

function Builtins.cd(args)
    local parser = argparse('cd', 'Change directory.')
    parser:argument('dir', 'Target directory'):default(Settings.home)
    local ok, parsed = Ppparse(parser, args)
    if not ok then return 1 end

    local old = parsed.dir == '-'
    if old then
        parsed.dir = posix.getenv('OLDPWD')
        if not parsed.dir then
            io.stderr:write(Name .. ': cd: OLDPWD not set')
            return 1
        end
    end

    local ok, err = posix.chdir(parsed.dir)
    if not ok then
        io.stderr:write(Name .. ': cd: ' .. err .. '\n')
        return 1
    end

    if old then print(parsed.dir) end

    posix.setenv('OLDPWD', Settings.cwd)
    Settings.cwd = posix.getcwd()
    return 0
end

function Builtins.exit(args)
    local parser = argparse('exit', 'exit' .. Name .. '.')
    parser:argument('code'):default('0'):convert(tonumber)
    local ok, res = Ppparse(parser, args)
    if not ok then return 1 end
    io.flush()
    os.exit(res.code)
end
