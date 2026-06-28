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

---@param input string
---@return Token[]?, err
function Tokenizer(input)
    local result = {}
    local pos = input:find("%S") -- Jump to first non-space
    while pos do
        local s = input:sub(pos, pos)
        if s == '$' then
            local pattern = '[^%w_]'           -- Until no int,char or _; TODO cant start with a number
            local next = input:sub(pos + 1, pos + 1)
            if next == '?' or next == '$' then -- $? returns status, $$ pid
                table.insert(result, { type = Tokens.VAR, content = next })
                pos = pos + 2
            elseif next:match(pattern) then                                 -- Just a regular $ no var (works if last char)
                table.insert(result, { type = Tokens.WORD, content = '$' }) -- TODO this adds a unnessary space between args
                pos = pos + 1
            else
                local _end = input:find(pattern, pos + 1)
                if not _end then -- Last item of input
                    table.insert(result, { type = Tokens.VAR, content = input:sub(pos + 1) })
                    break
                end
                table.insert(result, { type = Tokens.VAR, content = input:sub(pos + 1, _end - 1) })
                pos = _end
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
        elseif s == '|' then
            if (result[#result] or {}).type == Tokens.PIPE then
                return nil, 'syntax error: double pipe'
            end
            table.insert(result, { type = Tokens.PIPE })
            pos = pos + 1
        elseif s == ';' then
            table.insert(result, { type = Tokens.SEMI })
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
                        pos = nil                    -- TODO track EOF \ aka split line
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
        if not pos then -- Set pos to nil to prematurely exit
            break
        end
        pos = input:find("%S", pos) -- Jump to first non-space
    end
    return result, nil
end
