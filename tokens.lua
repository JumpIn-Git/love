Tokens = {
    EOF    = 0,
    WORD   = 1,
    QUOTED = 2, -- Substrings with different expansion ruling
    PIPE   = 3, -- |
    SEMI   = 4, -- ;
    VAR    = 5, -- $USER
    REDIR  = 6, -- < > >> >& <&
    OR     = 7, -- ||
    AND    = 8, -- &&
    -- BG  = 9, -- &
}

---@class Token
---@field type number
---@field content string|nil
---@field double boolean|nil
---@field expand boolean|nil
---@field assign boolean|nil
---@field fd number|boolean|nil -- redirection fd, or true when a word is an fd prefix

---@param input string
---@param pos integer
---@param offset integer|nil
---@return string
local function peek(input, pos, offset)
    local idx = pos + (offset or 1)
    return input:sub(idx, idx)
end

---@param input string
---@param content string
---@param pos integer|nil
---@return Token
local function word_token(input, content, pos)
    local token = { type = Tokens.WORD, content = content }
    if content:match("^[%w_][%w_]*=") then
        token.assign = true
    elseif content:match("^%d+$") then
        local after = pos and input:sub(pos, pos)
        if after == '<' or after == '>' then
            token.fd = true -- All-digit word glued to a redirection operator
        end
    end
    return token
end

---@param input string
---@param pos integer
---@return string, integer|nil
local function read_word(input, pos)
    local word = {}
    while pos <= #input do
        local char = input:sub(pos, pos)
        if char == "\\" then
            if pos < #input then
                table.insert(word, peek(input, pos, 1))
                pos = pos + 2
            else
                return table.concat(word), nil
            end
        elseif char == '$' then
            local next_char = peek(input, pos, 1)
            if next_char == '{' or next_char == '?' or next_char == '$' or next_char:match('[%w_]') then
                break
            end
            table.insert(word, char)
            pos = pos + 1
        elseif char:match("[%s'\";|<>]") then
            break
        else
            table.insert(word, char)
            pos = pos + 1
        end
    end
    return table.concat(word), pos
end

---@param input string
---@return Token[]?, string?
function Tokenizer(input)
    local result = {}
    local pos = input:find("%S")
    while pos do
        local s = input:sub(pos, pos)
        if s == '$' then
            local next_char = peek(input, pos, 1)
            if next_char == '{' then
                local close = input:find('}', pos + 2, true)
                if not close then
                    return nil, 'syntax error: unterminated param expansion'
                end
                local content = input:sub(pos + 2, close - 1)
                table.insert(result, { type = Tokens.VAR, content = content, expand = true })
                pos = close + 1
            elseif next_char == '?' or next_char == '$' then
                table.insert(result, { type = Tokens.VAR, content = next_char })
                pos = pos + 2
            elseif next_char == '' or next_char:match('[^%w_]') then
                local content, new_pos = read_word(input, pos)
                table.insert(result, word_token(input, content, new_pos))
                pos = new_pos
            else
                local stop = input:find('[^%w_]', pos + 1)
                if not stop then
                    table.insert(result, { type = Tokens.VAR, content = input:sub(pos + 1) })
                    break
                end
                table.insert(result, { type = Tokens.VAR, content = input:sub(pos + 1, stop - 1) })
                pos = stop
            end
        elseif s == "'" then
            local close = input:find("'", pos + 1, true)
            if not close then
                return nil, "syntax error: unterminated single-quoted string"
            end
            table.insert(result, { type = Tokens.QUOTED, content = input:sub(pos + 1, close - 1) })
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
                end
                from = close + 1
            end
        elseif s == '<' or s == '>' then
            local fd
            local prev = result[#result]
            if prev and prev.type == Tokens.WORD and prev.fd then
                fd = tonumber(prev.content)
                table.remove(result, #result)
            end
            local after = peek(input, pos, 1)
            if s == '>' and after == '>' then
                table.insert(result, { type = Tokens.REDIR, content = '>>', fd = fd })
                pos = pos + 2
            elseif after == '&' then
                table.insert(result, { type = Tokens.REDIR, content = s .. '&', fd = fd })
                pos = pos + 2
            else
                table.insert(result, { type = Tokens.REDIR, content = s, fd = fd })
                pos = pos + 1
            end
        elseif s == '|' or s == ';' then
            if s == '|' and peek(input, pos, 1) == '|' then
                table.insert(result, { type = Tokens.OR })
                pos = pos + 2
            else
                local tok_type = s == '|' and Tokens.PIPE or Tokens.SEMI
                table.insert(result, { type = tok_type })
                pos = pos + 1
            end
        elseif s == '&' then
            if peek(input, pos, 1) == '&' then
                if peek(input, pos, 2) == '&' then
                    return nil, 'syntax error: unexpected token &'
                end
                table.insert(result, { type = Tokens.AND })
                pos = pos + 2
            else
                return nil, 'syntax error: & isnt supported yet'
            end
        else
            local content, new_pos = read_word(input, pos)
            table.insert(result, word_token(input, content, new_pos))
            pos = new_pos
        end

        if pos == nil then
            break
        end
        pos = input:find("%S", pos)
    end
    return result, nil
end
