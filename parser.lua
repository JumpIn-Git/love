---@class Command
---@field program string
---@field args string[]
---@field pipe boolean

---@alias Commands Command[]

---@param token Token
local function evalToken(token)
    if token.type == Tokens.VAR then
        return token.content == '?' and Settings.status or (posix.getenv(token.content) or '')
    elseif token.type == Tokens.WORD then
        if token.content:sub(1, 1) == '~' then
            return ExpandTilde(token.content)
        end
        return token.content
    elseif token.type == Tokens.QUOTED then
        return token.content -- TODO
    end
end

---@param tokens Token[]
---@return Commands?, err
function Parse(tokens)
    local commands = {}
    local command = { program = nil, args = {} }
    local semiprefix
    for _, token in ipairs(tokens) do
        if token.type == Tokens.SEMI or token.type == Tokens.PIPE then
            if not command.program then
                if token.type == Tokens.SEMI and #commands == 0 and (not semiprefix) then -- Command can start with 1 semi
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
                    command.program = eval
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
