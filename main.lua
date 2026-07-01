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
    local input, done
    RL.handler_install(Settings.prompt(), function(str)
        RL.handler_remove()
        input = str
        done = true
    end)
    local fds = { [0] = { events = { IN = true } } }
    while true do
        posix.poll(fds, -1)
        if fds[0].revents.IN then RL.read_char() end
        if done then break end
    end
    if input == nil then --Ctrl+D
        os.exit(0)
    end

    local tokens, err = Tokenizer(input)
    if err then
        io.stderr:write(Name .. ': ' .. err .. '\n')
    elseif #tokens > 0 then
        local commands, err = Parse(tokens)
        if err then
            io.stderr:write(Name .. ': ' .. err .. '\n')
        else
            ExecuteCommands(commands)
        end
    end
end
