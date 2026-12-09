---@meta

-- The test runner replaces the global `assert` with luassert's. Its type
-- declarations leave out that the object can still be called like the built-in
-- `assert`, which is how the code under `lua/` uses it.

---@class (partial) Luassert
---@overload fun(v: any, message?: any, ...: any): any
