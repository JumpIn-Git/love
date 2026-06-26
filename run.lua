local function execp(program, args)
    local _, err, code = posix.execp(program, args)
    io.stderr:write(Name .. ': execp failed: ' .. (err or 'unknown error') .. '\n') -- If we reach this point it failed
    if code == posix.ENOENT then                                                    -- ENOENT (Not Found)
        posix._exit(127)
    elseif code == posix.EACCES then                                                -- EACCES (Permission Denied)
        posix._exit(126)
    else
        posix._exit(1)
    end
end

---@param command Command
function Run(command)
    local program, args = command.program, command.args
    if Settings.alias[program] then
        local alias = Settings.alias[program]
        args = MergeT(alias[2], args)
        program = alias[1]
    end

    local pid, err = posix.fork()
    if not pid then
        io.stderr:write(Name .. ': fork failed: ' .. (err or 'unknown error') .. '\n')
    elseif pid == 0 then -- Child process
        execp(program, args)
    else
        local _, reason, status = posix.wait(pid)
        if reason == 'exited' then
            Settings.status = status
        elseif reason == 'killed' then
            Settings.status = status + 128
        else
            Settings.status = 1
        end
    end
end

---@param commands Commands
function RunPipeline(commands)
    local n = #commands
    local pipes, children = {}, {}
    for i = 1, n - 1 do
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
        local program, args = command.program, command.args
        if Settings.alias[program] then
            local alias = Settings.alias[program]
            args = MergeT(alias[2], args)
            program = alias[1]
        end

        local pid, err = posix.fork()
        if not pid then
            io.stderr:write(Name .. ': fork failed: ' .. (err or 'unknown error') .. '\n')
        elseif pid == 0 then
            if i > 1 then -- Read from pipe, exclude first
                posix.dup2(pipes[i - 1].rd, 0)
            end
            if i < n then -- Write to pipe, exclude last
                posix.dup2(pipes[i].wr, 1)
            end

            closePipes(pipes)

            execp(program, args)
        else
            children[i] = pid -- Remember all pid's to wait
        end
    end

    closePipes(pipes)

    for i = 1, n do
        local _, reason, status = posix.wait(children[i])
        if reason == 'exited' then
            Settings.status = status
        elseif reason == 'killed' then
            Settings.status = status + 128
        else
            Settings.status = 1
        end
    end
end

---@param commands Commands
function ExecuteCommands(commands)
    local pipeline = {}
    for _, command in ipairs(commands) do
        table.insert(pipeline, command)
        if not command.pipe then
            RunPipeline(pipeline)
            pipeline = {}
        end
    end
end
