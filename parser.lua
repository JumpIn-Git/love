---@class Command
---@field program string
---@field args string[]
---@field pipe boolean

---@alias Commands Command[]

---@param token Token
local function evalToken(token)
    if token.type == Tokens.VAR then
        if token.content == '?' then
            return Settings.status
        elseif token.content == '$' then
            return posix.getpid().pid
        else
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
---@return Commands?, err | Commands, err
function Parse(tokens)
    local commands = {}
    local command = { program = nil, args = {} }
    local semiprefix
    for _, token in ipairs(tokens) do
        if token.type == Tokens.SEMI or token.type == Tokens.PIPE then
            if not command.program then
                if token.type == Tokens.SEMI and #commands == 0 and (not semiprefix) then -- Command can start with 1 semi; TODO move this logic to tokenizer
                    semiprefix = true
                    goto ignore
                else -- Cmd starting with pipe is invalid
                    return nil, 'syntax error near unexpected token: ' .. (token.type == Tokens.SEMI and ';' or '|')
                end
            end
            command.pipe = token.type == Tokens.PIPE
            table.insert(commands, command)
            command = { program = nil, args = {} }
            ::ignore::
        else
            local eval = evalToken(token)
            if eval ~= '' then
                if not command.program then
                    if Settings.alias[eval] then
                        local alias = Settings.alias[eval]
                        command.program = alias[1]
                        command.args = alias[2]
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
