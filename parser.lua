---@class Command
---@field program string
---@field args string[]
---@field pipe boolean

---@alias Commands Command[]

---@param type number
---@param content string
local function evalToken(type, content)
    if type == Tokens.VAR then
        return content == '?' and Settings.status or (posix.getenv(content) or '')
    elseif type == Tokens.WORD then
        if content:sub(1, 1) == '~' then
            return ExpandTilde(content)
        end
        return content
    elseif type == Tokens.QUOTED then
        return content -- TODO
    end
end

---@param tokens Token[]
---@return Commands|nil, err
function Parse(tokens)
    local commands = {}
    local command = { program = nil, args = {} }
    for _, token in ipairs(tokens) do
        local type, content = table.unpack(token)
        if type == Tokens.SEMI or type == Tokens.PIPE then
            if not command.program then
                return nil, 'syntax error near unexpected token: ' .. content
            end
            command.pipe = type == Tokens.PIPE
            table.insert(commands, command)
            command = { program = nil, args = {} }
        else
            local eval = evalToken(type, content)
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
