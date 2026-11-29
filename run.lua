local bit = require 'bit'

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

---@param r Redirect
---@return integer?, err
local function openTarget(r)
    if r.op == '>' or r.op == '>>' then
        local flags = bit.bor(posix.O_WRONLY, posix.O_CREAT,
            r.op == '>>' and posix.O_APPEND or posix.O_TRUNC)
        return posix.open(r.target, flags, 'rw-rw-rw-')
    end
    return posix.open(r.target, posix.O_RDONLY)
end

---@param redirs Redirect[]?
---@param installed integer[]? fds to track so they can be closed again
---@return boolean
local function ApplyRedirs(redirs, installed)
    if not redirs then return true end
    for _, r in ipairs(redirs) do
        if r.op == '>&' or r.op == '<&' then
            if r.target == '-' then
                posix.close(r.fd)
            elseif not posix.dup2(r.target, r.fd) then
                io.stderr:write(Name .. ': ' .. r.target .. ': bad file descriptor\n')
                return false
            elseif installed then
                table.insert(installed, r.fd)
            end
        else
            local fd, err = openTarget(r)
            if not fd then
                io.stderr:write(Name .. ': ' .. (err or 'cannot redirect') .. '\n')
                return false
            end
            if fd ~= r.fd then
                local ok = posix.dup2(fd, r.fd)
                posix.close(fd)
                if not ok then
                    io.stderr:write(Name .. ': ' .. r.target .. ': cannot redirect\n')
                    return false
                end
            end
            if installed then
                table.insert(installed, r.fd)
            end
        end
    end
    return true
end

---@param redirs Redirect[]
---@return table[]
local function SaveFds(redirs)
    local saved = {}
    for _, r in ipairs(redirs) do
        local backup = posix.dup(r.fd)
        if backup then
            table.insert(saved, { fd = r.fd, backup = backup })
        end
    end
    return saved
end

---@param saved table[]
---@param installed integer[]?
local function RestoreFds(saved, installed)
    local restored = {}
    for i = #saved, 1, -1 do
        posix.dup2(saved[i].backup, saved[i].fd)
        posix.close(saved[i].backup)
        restored[saved[i].fd] = true
    end
    for _, fd in ipairs(installed or {}) do
        if fd > 2 and not restored[fd] then
            posix.close(fd) -- Fd was closed before redirection, close it again
        end
    end
end

---@param command Command
function Run(command)                                                  -- Non pipe single command
    if Builtins[command.program] then
        local saved, installed
        if command.redirs and #command.redirs > 0 then
            io.flush()
            installed = {}
            saved = SaveFds(command.redirs)
            if not ApplyRedirs(command.redirs, installed) then
                RestoreFds(saved, installed)
                Settings.status = 1
                return
            end
        end
        Settings.status = Builtins[command.program](command.args) or 0 -- Run non-piping builtins in parent
        io.flush()
        if saved then RestoreFds(saved, installed) end
        return
    end
    io.flush()
    local pid, err = posix.fork()
    if not pid then
        io.stderr:write(Name .. ': fork failed: ' .. (err or 'unknown error') .. '\n')
    elseif pid == 0 then -- Child process
        if not ApplyRedirs(command.redirs) then posix._exit(1) end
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

    io.flush()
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

            if not ApplyRedirs(command.redirs) then posix._exit(1) end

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
