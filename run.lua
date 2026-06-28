local function execp(program, args)
    local _, err, code = posix.execp(program, args)
    io.stderr:write(Name .. ': execp failed: ' .. (err or 'unknown error') .. '\n') -- If we reach this point it failed
    if code == posix.ENOENT then                                                    -- (Not Found)
        posix._exit(127)
    elseif code == posix.EACCES then                                                -- (Permission Denied)
        posix._exit(126)
    else
        posix._exit(1)
    end
end
local function wait(pid) -- Wait on child pid and save status
    local _, reason, status = posix.wait(pid)
    if reason == 'exited' then
        Settings.status = status
    elseif reason == 'killed' then
        Settings.status = status + 128
    else
        Settings.status = 1
    end
end

---@param command Command
function Run(command)
    local pid, err = posix.fork()
    if not pid then
        io.stderr:write(Name .. ': fork failed: ' .. (err or 'unknown error') .. '\n')
    elseif pid == 0 then -- Child process
        execp(command.program, command.args)
    else
        wait(pid)
    end
end

---@param commands Commands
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

    local function closePipes(pipes)
        for _, p in ipairs(pipes) do
            posix.close(p.rd)
            posix.close(p.wr)
        end
    end

    for i, command in ipairs(commands) do
        local pid, err = posix.fork()
        if not pid then
            io.stderr:write(Name .. ': fork failed: ' .. (err or 'unknown error') .. '\n')
        elseif pid == 0 then
            if i > 1 then -- Read from pipe, exclude first
                posix.dup2(pipes[i - 1].rd, 0)
            end
            if i < l then -- Write to pipe, exclude last
                posix.dup2(pipes[i].wr, 1)
            end

            closePipes(pipes)

            execp(command.program, command.args)
        else
            children[i] = pid -- Remember all pid's to wait
        end
    end

    closePipes(pipes)

    for i = 1, l do
        wait(children[i])
    end
end

---@param commands Commands
function ExecuteCommands(commands)
    for _, command in ipairs(commands) do
        local program = command.program
        if Settings.alias[program] then
            local alias = Settings.alias[program]
            command.args = MergeT(alias[2], command.args)
            command.program = alias[1]
        end
    end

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
