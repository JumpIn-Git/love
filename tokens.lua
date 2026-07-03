Tokens = {
    EOF    = 0,
    WORD   = 1, -- Commands, arguments, variable names
    QUOTED = 2, -- Substrings with differnet expansion ruling
    PIPE   = 3, -- |
    SEMI   = 4, -- ;
    VAR    = 5, -- $USER
}

---@class Token
---@field type number
---@field content string|nil
---@field double boolean
---@field expand boolean

---@param input string
---@return Token[]?, err
function Tokenizer(input)
    local result = {}
    local pos = input:find("%S") -- Jump to first non-space
    while pos do
        local s = input:sub(pos, pos)
        if s == '$' then
            local pattern = '[^%w_]' -- Until no int,char or _
            local next = input:sub(pos + 1, pos + 1)
            if next == '{' then
                local to = input:find('}', pos + 2, true)
                if not to then return nil, 'syntax error: unterminated param expansion' end
                local content = input:sub(pos + 2, to - 1)
                table.insert(result, { type = Tokens.VAR, content = content, expand = true })
                pos = to + 1
            elseif next == '?' or next == '$' then -- $? returns status, $$ pid
                table.insert(result, { type = Tokens.VAR, content = next })
                pos = pos + 2
            elseif next:match(pattern) then                                 -- Just a regular $ no var (works if last char)
                table.insert(result, { type = Tokens.WORD, content = '$' }) -- TODO this adds a unnessary space between args
                pos = pos + 1
            else
                local to = input:find(pattern, pos + 1)
                if not to then -- Last item of input
                    table.insert(result, { type = Tokens.VAR, content = input:sub(pos + 1) })
                    break
                end
                table.insert(result, { type = Tokens.VAR, content = input:sub(pos + 1, to - 1) })
                pos = to
            end
        elseif s == '\'' then
            local close = input:find("'", pos + 1, true)
            if not close then
                return nil, "syntax error: unterminated single-quoted string"
            end
            table.insert(result, { type = Tokens.QUOTED, content = input:sub(pos + 1, close - 1) }) -- ' doesnt need any special \ handling
            pos = close + 1
        elseif s == '"' then
            local from = pos + 1
            while true do
                local close = input:find('"', from, true)
                if not close then
                    return nil, "syntax error: unterminated double-quoted string"
                end
                local slashes = 0
                while close - slashes - 1 >= 1 and input:sub(close - slashes - 1, close - slashes - 1) == '\\' do
                    slashes = slashes + 1
                end
                if slashes % 2 == 0 then
                    local raw = input:sub(pos + 1, close - 1)
                    table.insert(result, { type = Tokens.QUOTED, content = raw:gsub('\\(.)', '%1'), double = true })
                    pos = close + 1
                    break
                else
                    from = close + 1 -- Found " was escaped, move on
                end
            end
        elseif s == '|' or s == ';' then
            local type = s == '|' and Tokens.PIPE or Tokens.SEMI
            if #result == 0 or result[#result].type == type then
                return nil, 'syntax error: unexpected token ' .. s
            end
            table.insert(result, { type = type })
            pos = pos + 1
        else
            local word = {}
            while pos <= #input do
                local char = input:sub(pos, pos)
                if char == "\\" then
                    if pos ~= #input then
                        table.insert(word, input:sub(pos + 1, pos + 1))
                        pos = pos + 2
                    else
                        pos = nil -- TODO track EOF \ aka split line
                        break
                    end
                elseif char:match("[%s'\";|$]") then -- Main loop will handle this
                    break
                else
                    table.insert(word, char)
                    pos = pos + 1
                end
            end
            table.insert(result, { type = Tokens.WORD, content = table.concat(word) })
        end
        if pos == nil then
            break
        end
        pos = input:find("%S", pos) -- Jump to next non-space
    end
    return result, nil
end
