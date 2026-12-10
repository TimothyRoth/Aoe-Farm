#!/usr/bin/env python3
"""Runs the addon against a fake of the WoW API, outside the game:  python3 tests/run.py

No Lua binary is needed: a Lua shared library is loaded through ctypes (liblua5.1 when it
is installed, as the game runs Lua 5.1; liblua5.4 otherwise). AOEFARM_LUA=/path/to/liblua.so
picks one. The exit code is 0 when every test passed.
"""
import ctypes
import ctypes.util
import os
import sys

here = os.path.dirname(os.path.abspath(__file__))
addon = os.path.join(here, '..', 'AoEFarm.lua')
wanted = os.environ.get("AOEFARM_LUA")
names = [wanted] if wanted else ["liblua5.1.so.0", ctypes.util.find_library("lua5.1"),
                                 "liblua5.4.so.0", ctypes.util.find_library("lua5.4"), ctypes.util.find_library("lua")]
lua = None
for name in names:
    if not name:
        continue
    try:
        lua = ctypes.CDLL(name)
        break
    except OSError:
        pass
if lua is None:
    sys.exit("no Lua shared library found (sudo apt install liblua5.1-0)")
lua.luaL_newstate.restype = ctypes.c_void_p
lua.luaL_openlibs.argtypes = [ctypes.c_void_p]
lua.luaL_loadstring.argtypes = [ctypes.c_void_p, ctypes.c_char_p]
lua.lua_tolstring.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.c_void_p]
lua.lua_tolstring.restype = ctypes.c_char_p
try:  # Lua 5.2 and later
    lua.lua_pcallk.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.c_int, ctypes.c_int, ctypes.c_long, ctypes.c_void_p]
    def pcall(state):
        return lua.lua_pcallk(state, 0, 0, 0, 0, None)
except AttributeError:  # Lua 5.1
    lua.lua_pcall.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.c_int, ctypes.c_int]
    def pcall(state):
        return lua.lua_pcall(state, 0, 0, 0)

state = lua.luaL_newstate()
lua.luaL_openlibs(state)
code = "io.write('(', _VERSION, ')\\n')\nADDON_FILE = %r\ndofile(%r)" % (addon, os.path.join(here, "harness.lua"))
if lua.luaL_loadstring(state, code.encode()) or pcall(state):
    sys.stdout.flush()
    sys.exit("LUA ERROR: " + lua.lua_tolstring(state, -1, None).decode())
