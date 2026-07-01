local ffi = require("ffi")
local bit = require("bit")

ffi.cdef[[
    typedef int pid_t;
    typedef unsigned int uid_t;
    typedef unsigned int gid_t;

    typedef struct pollfd {
        int fd;
        short events;
        short revents;
    } pollfd;

    typedef struct passwd {
        char *pw_name;
        char *pw_passwd;
        uid_t pw_uid;
        gid_t pw_gid;
        char *pw_gecos;
        char *pw_dir;
        char *pw_shell;
    } passwd;
]]

ffi.cdef[[
    int poll(struct pollfd *fds, unsigned long nfds, int timeout);

    int pipe(int pipefd[2]);
    int close(int fd);
    int dup2(int oldfd, int newfd);
    pid_t fork(void);
    int execvp(const char *file, char **argv);
    void _exit(int status);
    pid_t waitpid(pid_t pid, int *status, int options);
    char *getcwd(char *buf, size_t size);
    int chdir(const char *path);
    char *getenv(const char *name);
    int setenv(const char *name, const char *value, int overwrite);
    uid_t getuid(void);
    pid_t getpid(void);
    struct passwd *getpwuid(uid_t uid);
    struct passwd *getpwnam(const char *name);
    char *strerror(int errnum);
]]

local C = ffi.C

local POLL_EVENT_MAP = {
    IN    = 0x001,
    PRI   = 0x002,
    OUT   = 0x004,
    ERR   = 0x008,
    HUP   = 0x010,
    NVAL  = 0x020,
    RDNORM = 0x040,
    RDBAND = 0x080,
    WRNORM = 0x100,
    WRBAND = 0x200,
}

local function err(e)
    return ffi.string(C.strerror(e)), e
end

local posix = {
    ENOENT = 2,
    EACCES = 13,
    WNOHANG = 1,
    WUNTRACED = 2,
}

function posix.fork()
    local pid = C.fork()
    if pid < 0 then
        local e = ffi.errno()
        return nil, err(e)
    end
    return pid
end

function posix.execp(path, argt)
    local argc = #argt + 2
    local argv = ffi.new("const char*[?]", argc)
    argv[0] = path
    for i = 1, #argt do
        argv[i] = argt[i]
    end
    argv[argc - 1] = nil
    C.execvp(path, ffi.cast("char**", argv))
    local e = ffi.errno()
    return nil, err(e)
end

function posix._exit(status)
    C._exit(status)
end

function posix.wait(pid, options)
    options = options or 0
    local status = ffi.new("int[1]")
    local ret = C.waitpid(pid or -1, status, options)
    if ret < 0 then
        local e = ffi.errno()
        return nil, err(e)
    end
    if ret == 0 then
        return 0, "running", 0
    end
    local s = status[0]
    if bit.band(s, 0x7f) == 0 then
        return ret, "exited", bit.rshift(s, 8)
    elseif bit.band(s, 0xff) == 0x7f then
        return ret, "stopped", bit.rshift(s, 8)
    elseif s == 0xffff then
        return ret, "continued", 0
    else
        return ret, "killed", bit.band(s, 0x7f)
    end
end

function posix.close(fd)
    if C.close(fd) < 0 then
        local e = ffi.errno()
        return nil, err(e)
    end
    return 0
end

function posix.pipe()
    local p = ffi.new("int[2]")
    if C.pipe(p) < 0 then
        local e = ffi.errno()
        return nil, nil, err(e)
    end
    return p[0], p[1]
end

function posix.dup2(oldfd, newfd)
    local ret = C.dup2(oldfd, newfd)
    if ret < 0 then
        local e = ffi.errno()
        return nil, err(e)
    end
    return ret
end

function posix.chdir(path)
    if C.chdir(path) < 0 then
        local e = ffi.errno()
        return nil, err(e)
    end
    return 0
end

function posix.getcwd()
    local size = 4096
    local buf = ffi.new("char[?]", size)
    if C.getcwd(buf, size) == nil then
        local e = ffi.errno()
        return nil, err(e)
    end
    return ffi.string(buf)
end

function posix.getenv(name)
    local p = C.getenv(name)
    if p == nil then return nil end
    return ffi.string(p)
end

function posix.setenv(name, value, overwrite)
    if overwrite == nil then overwrite = 1 end
    if C.setenv(name, value, overwrite) < 0 then
        local e = ffi.errno()
        return nil, err(e)
    end
    return 0
end

function posix.poll(fds, timeout)
    timeout = timeout or -1
    local fdlist, fdmap, nfds = {}, {}, 0
    for fd, ent in pairs(fds) do
        if type(fd) == "number" and type(ent) == "table" then
            nfds = nfds + 1
            fdlist[nfds] = fd
            fdmap[fd] = nfds
        end
    end

    if nfds == 0 then return 0 end

    local pfds = ffi.new("pollfd[?]", nfds)
    for i = 1, nfds do
        pfds[i - 1].fd = fdlist[i]
        local events = 0
        local entev = fds[fdlist[i]].events
        if entev then
            for name, flag in pairs(POLL_EVENT_MAP) do
                if entev[name] then
                    events = bit.bor(events, flag)
                end
            end
        end
        pfds[i - 1].events = events
    end

    local ret = C.poll(pfds, nfds, timeout)
    if ret < 0 then
        local e = ffi.errno()
        return nil, err(e)
    end

    for i = 1, nfds do
        local revents = pfds[i - 1].revents
        local revtab = {}
        for name, flag in pairs(POLL_EVENT_MAP) do
            if bit.band(revents, flag) ~= 0 then
                revtab[name] = true
            end
        end
        fds[fdlist[i]].revents = revtab
    end

    return ret
end

function posix.getuid()
    return C.getuid()
end

function posix.getpid()
    return { pid = C.getpid() }
end

local function passwd_to_table(pw)
    if pw == nil then
        local e = ffi.errno()
        if e ~= 0 then
            return nil, err(e)
        end
        return nil, "User not found"
    end
    return {
        pw_name   = ffi.string(pw.pw_name),
        pw_passwd = ffi.string(pw.pw_passwd),
        pw_uid    = pw.pw_uid,
        pw_gid    = pw.pw_gid,
        pw_gecos  = ffi.string(pw.pw_gecos),
        pw_dir    = ffi.string(pw.pw_dir),
        pw_shell  = ffi.string(pw.pw_shell),
    }
end

function posix.getpwuid(uid)
    return passwd_to_table(C.getpwuid(uid))
end

function posix.getpwnam(name)
    return passwd_to_table(C.getpwnam(name))
end

return posix
