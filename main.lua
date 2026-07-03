Name = 'pojit'
require 'lib'
require 'tokens'
require 'parser'
require 'builtins'
require 'run'

Settings = require 'settings'
local parser = argparse(Name, 'A luaJIT shell.')
parser:flag('-v --version', 'Display version and exit')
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
        local commands, err = Parse(tokens)
        if not commands then
            io.stderr:write(err .. '\n')
        else
            ExecuteCommands(commands)
        end
    end
end
