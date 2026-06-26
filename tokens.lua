Tokens = {
    EOF    = 0,
    WORD   = 1, -- Commands, arguments, variable names
    QUOTED = 2, -- Substrings with differnet expansion ruling
    PIPE   = 3, -- |
    SEMI   = 4, -- ;
    VAR    = 5, -- $USER
}

---@class Token
---@field [1] number
---@field [2] string|nil

---@param input string
---@return Token[]|nil, err
function Tokenizer(input)
    local result = {}
    local pos = input:find("%S") -- Jump to first non-space
    while pos do
        local s = input:sub(pos, pos)
        if s == '$' then
            local pattern = '[^%w_]' -- Until no int,char or _
            if input:sub(pos + 1, pos + 1) == '?' then
                table.insert(result, { Tokens.VAR, '?' })
                pos = pos + 2
            elseif input:sub(pos + 1, pos + 1):match(pattern) or input:sub(pos + 1, pos + 1) == '' then
                table.insert(result, { Tokens.WORD, '$' }) -- TODO this adds a unnessary space between args
                pos = pos + 1
            else
                local _end = input:find(pattern, pos + 1)
                if not _end then -- Last item of input
                    table.insert(result, { Tokens.VAR, input:sub(pos + 1) })
                    break
                end
                table.insert(result, { Tokens.VAR, input:sub(pos + 1, _end - 1) })
                pos = _end
            end
        elseif s == '\'' or s == '"' then -- TODO is this shit working
            local tmppos = pos + 1
            while true do
                local quote = input:find(s, tmppos, true)
                if not quote then
                    return nil, ('syntax error: unterminated string')
                end

                local slashpos = quote - 1
                local slashes = 0
                while input:sub(slashpos, slashpos) == '\\' do
                    slashes = slashes + 1
                    slashpos = slashpos - 1
                end
                if slashes % 2 == 0 then
                    table.insert(result, { Tokens.QUOTED, input:sub(pos + 1, quote - 1) })
                    pos = quote + 1
                    break
                else
                    tmppos = quote + 1
                end
            end
        elseif s == '|' then
            if #result > 0 and result[#result][1] == Tokens.PIPE then
                return nil, 'syntax error: double pipe'
            end
            table.insert(result, { Tokens.PIPE })
            pos = pos + 1
        elseif s == ';' then
            table.insert(result, { Tokens.SEMI })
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
                        pos = pos + 1                -- TODO track EOF \ aka split line
                    end
                elseif char:match("[%s'\";|$]") then -- Main loop will handle this
                    break
                else
                    table.insert(word, char)
                    pos = pos + 1
                end
            end
            table.insert(result, { Tokens.WORD, table.concat(word) })
        end
        pos = input:find("%S", pos) -- Jump to first non-space
    end
    return result, nil
end
