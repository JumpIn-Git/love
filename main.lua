Name = 'pojit'
require 'lib'
require 'tokens'
require 'parser'
require 'builtins'
require 'run'

Settings = require 'settings'
local parser = argparse(Name, 'A luaJIT shell.')
parser:flag('-v --version', 'Display version and exit')
parser:flag('-d --debug', 'Print tokenized input and skip execution')
local res = parser:parse()
if res.version then
    print(Settings.version); os.exit(0)
end

while true do
    local input = RL.readline(Settings.prompt())
    if input == '(null)' then --Ctrl+D
        os.exit(0)
    end

    local tokens, err = Tokenizer(input)
    if not tokens then
        io.stderr:write(Name .. ': ' .. err .. '\n')
    elseif #tokens > 0 then
        if res.debug then
            for _, t in ipairs(tokens) do
                print("{")
                for k,v in pairs(t) do
                    print(("  %s = %s"):format(tostring(k), tostring(v)))
                end
                print("}")
            end
        else
            local commands, err = Parse(tokens)
            if not commands then
                io.stderr:write(err .. '\n')
            else
                ExecuteCommands(commands)
            end
        end
    end
end
