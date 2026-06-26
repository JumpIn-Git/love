input = "aaaa \" ewfnwuefeufwuf \\\\"
local result = {}
local pos = input:find("%S") -- Jump to first non-space
while pos do
    local s = input:sub(pos, pos)
    if s == '\'' or s == '"' then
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
                table.insert(result, { input:sub(pos + 1, quote - 1) })
                print(result[1][1])
            else
                tmppos = quote + 1
            end
        end
    end
    pos = input:find("%S", pos) -- Jump to first non-space
end
