---@class Command
---@field program string
---@field args string[]
---@field pipe boolean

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
                io.stderr:write(Name .. ': can\'t set ' .. name ' to default (:=)')
            end
            return default
        end
        return var
    elseif op == "=" then
        if not var then
            local _, err = posix.setenv(name, default)
            if err then
                io.stderr:write(Name .. ': can\'t set ' .. name ' to default (=)')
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
    error('Wrong regex! Make a issue.')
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
                local content, err = expandVar(token.content)
                return content, err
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

---@param tokens Token[]
---@return Command[]?, err
function Parse(tokens)
    local commands = {}
    local command = { program = nil, args = {} }
    for _, token in ipairs(tokens) do
        if token.type == Tokens.SEMI or token.type == Tokens.PIPE then
            command.pipe = token.type == Tokens.PIPE
            table.insert(commands, command)
            command = { program = nil, args = {} }
        else
            local eval, err = evalToken(token)
            if err then
                io.stderr:write(Name .. ': ' .. eval .. ': ' .. err .. '\n') -- :? or ?, print error and dont save command
                command = { program = nil, args = {} }
            elseif eval ~= '' or token.type == Tokens.QUOTED then            -- Empty strings should still be added to args (POSIX)
                if not command.program then
                    if Settings.alias[eval] then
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
    end
    if command.program then
        table.insert(commands, command)
    end
    return commands, nil
end
