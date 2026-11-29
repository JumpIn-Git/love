---@class Redirect
---@field op string        -- < > >> >& <&
---@field fd integer       -- descriptor being redirected
---@field target string|integer -- file name, or descriptor for >& / <& (- closes)

---@class Command
---@field program string
---@field args string[]
---@field env table<string,string>
---@field pipe boolean
---@field redirs Redirect[]

---@return string, err
local function expandVar(content) ---@param content string
    local name, op, default = content:match("^([%w_]+)(:[%-%+=%?])(.*)$") -- Find :{} patterns
    if not name then
        name, op, default = content:match("^([%w_]+)([%-%+=%?])(.*)$")    -- Find {} patterns
    end
    if not name then                                                      -- Regular var
        return posix.getenv(content) or ''
    end

    local var = posix.getenv(name)
    if op == ":-" then
        return (not var or var == '') and default or var
    elseif op == "-" then
        return (not var) and default or var
    elseif op == ":=" then
        if not var or var == '' then
            local _, err = posix.setenv(name, default)
            if err then
                io.stderr:write(Name .. ': can\'t set ' .. name .. ' to default (:=)')
            end
            return default
        end
        return var
    elseif op == "=" then
        if not var then
            local _, err = posix.setenv(name, default)
            if err then
                io.stderr:write(Name .. ': can\'t set ' .. name .. ' to default (=)')
            end
            return default
        end
        return var
    elseif op == ":?" then
        if not var or var == '' then
            return name, default -- default holds the error msg
        end
        return var
    elseif op == "?" then
        if not var then
            return name, default
        end
        return var
    elseif op == ":+" then
        if not var or var == '' then
            return ''
        end
        return default
    elseif op == "+" then
        if not var then
            return ''
        end
        return default
    end
end

---@return string?, err
---@param token Token
local function evalToken(token)
    if token.type == Tokens.VAR then
        if token.content == '?' then
            return tostring(Settings.status)
        elseif token.content == '$' then
            return tostring(posix.getpid().pid)
        else
            if token.expand then
                return expandVar(token.content)
            end
            return (posix.getenv(token.content) or '')
        end
    elseif token.type == Tokens.WORD then
        if token.content:sub(1, 1) == '~' then
            return ExpandTilde(token.content)
        end
        return token.content
    elseif token.type == Tokens.QUOTED then
        if token.double then
            return token.content -- TODO
        end
        return token.content
    end
end

---@return string?, string?
function SetEnv(command)
    for name, value in pairs(command.env) do
        local _, err = posix.setenv(name, value)
        if err then return name, err end
    end
end

---@param tokens Token[]
---@return Command[]?, err
function Parse(tokens)
    local commands = {}
    local command = { program = nil, args = {}, env = {}, redirs = {} }
    local i, n = 1, #tokens
    while i <= n do
        local token = tokens[i]
        if token.type == Tokens.SEMI or token.type == Tokens.PIPE then
            if not command.program and next(command.env) then
                local name, err = SetEnv(command) -- Just a NAME=VAL should set it globally
                if err then
                    io.stderr:write(Name .. ': ' .. name .. ': ' .. err .. '\n')
                end
            end
            if command.program then
                command.pipe = token.type == Tokens.PIPE
                table.insert(commands, command)
            end
            command = { program = nil, args = {}, env = {}, redirs = {} }
        elseif token.type == Tokens.REDIR then
            local target_token = tokens[i + 1]
            if not target_token or target_token.type == Tokens.REDIR
                or target_token.type == Tokens.PIPE or target_token.type == Tokens.SEMI then
                return nil, 'syntax error: unexpected token ' .. token.content
            end
            i = i + 1
            local target, err = evalToken(target_token)
            if err then
                io.stderr:write(Name .. ': ' .. target .. ': ' .. err .. '\n')
                command = { program = nil, args = {}, env = {}, redirs = {} }
            elseif target == '' then
                return nil, 'syntax error: empty redirection target'
            else
                local fd = token.fd or (token.content:sub(1, 1) == '<' and 0 or 1)
                if token.content == '>&' or token.content == '<&' then
                    if target ~= '-' and not target:match('^%d+$') then
                        return nil, 'syntax error: bad file descriptor: ' .. target
                    end
                    local target = target == '-' and '-' or tonumber(target)
                end
                table.insert(command.redirs, { op = token.content, fd = fd, target = target })
            end
        else
            local eval, err = evalToken(token)
            if err then
                io.stderr:write(Name .. ': ' .. eval .. ': ' .. err .. '\n')
                command = { program = nil, args = {}, env = {}, redirs = {} }
            elseif eval ~= '' or token.type == Tokens.QUOTED then
                if not command.program then
                    if token.assign then
                        local name, value = eval:match("^([%w_]+)=(.*)$")
                        if name then
                            command.env[name] = value
                        end
                    elseif Settings.alias[eval] then
                        local alias = Settings.alias[eval]
                        command.program = alias[1]
                        command.args = { unpack(alias[2]) }
                    else
                        command.program = eval
                    end
                else
                    table.insert(command.args, eval)
                end
            end
        end
        i = i + 1
    end
    if not command.program and next(command.env) then
        local name, err = SetEnv(command)
        if err then
            io.stderr:write(Name .. ': ' .. name .. ': ' .. err .. '\n')
        end
    end
    if command.program then
        table.insert(commands, command)
    end
    return commands, nil
end
