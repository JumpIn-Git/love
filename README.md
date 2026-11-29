# TOOD
- [ ] update parser for AND and OR and make the parser detect content:match("^[%w_][%w_]*=") (variable assignment) at the start of a command. without a command set globally, store in shell only env variable map (unless it was already exported, just reexport new var (ps how to check this good))
- [ ] add export builtin taking name and value, if value empty dont set unless in shell only env map
