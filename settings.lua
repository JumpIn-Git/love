local Settings = {
    version = '0.0.0',
    alias = { ls = { 'ls', { '--color=auto' }, } },
    status = 0
}

Settings.home = posix.getenv('HOME') or (posix.getpwuid(posix.getuid()) or {}).pw_dir or (function()
    io.stderr:write('shell-init: No HOME found, defaulting to root\n')
    return '/'
end)()
Settings.cwd = posix.getcwd() or (function()
    io.stderr:write('shell-init: error retrieving current directory, rescuing to HOME\n')
    if posix.chdir(Settings.home) then
        return Settings.home
    elseif Settings.home ~= '/' and posix.chdir('/') then
        return '/'
    end
    io.stderr:write('shell-init: critical error, unable to bind working directory\n')
    return '/'
end)()
posix.setenv('OLDPWD', Settings.cwd)

Settings.prompt = function()
    local cyan   = "\27[36m"
    local green  = "\27[32m"
    local reset  = "\27[0m"
    local white  = "\27[37m"

    local prefix = ""
    if Settings.cwd ~= Settings.home then
        prefix = cyan .. Settings.cwd
    else
        prefix = cyan .. '~'
    end

    return prefix .. white ..
        (Settings.status ~= 0 and
            (green .. string.format(' [%s]', Settings.status) .. white) or '')
        .. ' λ ' .. reset
end

return Settings
