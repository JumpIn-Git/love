---@alias err string|nil
_G.posix = require 'posix'
_G.argparse = require 'argparse'
RL = require 'readline'
RL.set_readline_name(Name)
table.unpack = unpack

function MergeT(t1, t2)
    local t = require 'table.new' (#t1 + #t2, 0)
    for i = 1, #t1 do
        t[i] = t1[i]
    end
    for i = 1, #t2 do
        t[i + #t1] = t2[i]
    end
    return t
end

---@param s string
function ExpandTilde(s)
    if s:sub(2, 2) == '/' then
        return Settings.home .. s:sub(2)
    end

    local nextSlash = s:find('/', nil, true)
    local username, rest
    if not nextSlash then
        username = s:sub(2)
        rest = ""
    else
        username = s:sub(2, nextSlash - 1)
        rest = s:sub(nextSlash)
    end
    local home = (posix.getpwnam(username) or {}).pw_dir
    if home then
        return home .. rest
    else
        return s
    end
end

function Ppparse(parser, args) -- Pretty pparse, same output as parse (argparse)
    local ok, res = parser:pparse(args)
    if not ok then
        io.stderr:write(("%s\n\nError: %s\n"):format(parser:get_usage(), res))
    end
    return ok, res
end
