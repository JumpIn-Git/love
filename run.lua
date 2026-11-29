local function execp(program, args)
    local _, err, code = posix.execp(program, args)
    io.stderr:write(Name .. ': ' .. (err or 'unknown error') .. '\n') -- If we reach this point it failed
    posix._exit(code == posix.ENOENT and 127 or code == posix.EACCES and 126 or 1)
end
local function wait(pid) -- Wait on child pid and save status
    local _, reason, status = posix.wait(pid)
    Settings.status =
        reason == 'exited' and status or reason == 'killed' and status + 128 or 1
end

---@param command Command
function Run(command)                                                  -- Non pipe single command
    if Builtins[command.program] then
        Settings.status = Builtins[command.program](command.args) or 0 -- Run non-piping builtins in parent
        return
    end
    local pid, err = posix.fork()
    if not pid then
        io.stderr:write(Name .. ': fork failed: ' .. (err or 'unknown error') .. '\n')
    elseif pid == 0 then -- Child process
        local name, err = SetEnv(command)
        if err then
            io.stderr:write(Name .. ': ' .. name .. ': ' .. err .. '\n')
        end
        execp(command.program, command.args)
    else
        wait(pid)
    end
end

local function closePipes(pipes)
    for _, p in ipairs(pipes) do
        posix.close(p.rd)
        posix.close(p.wr)
    end
end

---@param commands Command[]
function RunPipeline(commands)
    local l = #commands
    local pipes, children = {}, {}
    for i = 1, l - 1 do
        local rd, wr = posix.pipe()
        if not rd then
            io.stderr:write(Name .. ': pipe failed\n')
            return
        end
        pipes[i] = { rd = rd, wr = wr }
    end

    for i, command in ipairs(commands) do
        local pid, err = posix.fork()
        if not pid then
            io.stderr:write(Name .. ': fork failed: ' .. (err or 'unknown error') .. '\n')
            closePipes(pipes)
            return
        elseif pid == 0 then
            if i > 1 then -- Read from pipe, exclude first
                posix.dup2(pipes[i - 1].rd, 0)
            end
            if i < l then -- Write to pipe, exclude last
                posix.dup2(pipes[i].wr, 1)
            end

            closePipes(pipes)

            local name, err = SetEnv(command)
            if err then
                io.stderr:write(Name .. ': ' .. name .. ': ' .. err .. '\n')
            end

            if Builtins[command.program] then
                posix._exit(Builtins[command.program](command.args) or 0)
            else
                execp(command.program, command.args)
            end
        else
            children[i] = pid -- Remember all pid's to wait for
        end
    end

    closePipes(pipes)

    for i = 1, l do
        wait(children[i])
    end
end

---@param commands Command[]
function ExecuteCommands(commands)
    local pipeline = {}
    for _, command in ipairs(commands) do
        if not command.pipe then
            if #pipeline == 0 then -- Standalone cmd
                Run(command)
            else                   -- End of pipeline
                table.insert(pipeline, command)
                RunPipeline(pipeline)
                pipeline = {}
            end
        else -- Pipe, add to pipeline
            table.insert(pipeline, command)
        end
    end
end
