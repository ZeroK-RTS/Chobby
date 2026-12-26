-----------------------------------------------------------------------------
-- JSON4Lua: JSON encoding / decoding support for the Lua language.
-- json Module.
-- Author: Craig Mason-Jones
-- Homepage: http://json.luaforge.net/
-- Version: 0.9.20
-- This module is released under the The GNU General Public License (GPL).
-- Please see LICENCE.txt for details.
--
-- USAGE:
-- This module exposes two functions:
--   encode(o)
--	 Returns the table / string / boolean / number / nil / json.null value as a JSON-encoded string.
--   decode(json_string)
--	 Returns a Lua object populated with the data encoded in the JSON string json_string.
--
-- REQUIREMENTS:
--   compat-5.1 if using Lua 5.0
--
-- CHANGELOG
--   0.9.20 Introduction of local Lua functions for private functions (removed _ function prefix).
--      Fixed Lua 5.1 compatibility issues.
--      Introduced json.null to have null values in associative arrays.
--      encode() performance improvement (more than 50%) through table.concat rather than ..
--      Introduced decode ability to ignore /**/ comments in the JSON string.
--   0.9.10 Fix to array encoding / decoding to correctly manage nil/null values in arrays.
-----------------------------------------------------------------------------

Spring.Utilities = Spring.Utilities or {}

-----------------------------------------------------------------------------
-- Imports and dependencies
-----------------------------------------------------------------------------
local math   = math
local string = string
local table  = table
-----------------------------------------------------------------------------
-- Module declaration
-----------------------------------------------------------------------------

json = {}
Spring.Utilities.json = json
-- Public functions

-- Private functions
local encodeString
local isArray
local isEncodable

-----------------------------------------------------------------------------
-- PUBLIC FUNCTIONS
-----------------------------------------------------------------------------
--- Encodes an arbitrary Lua object / variable.
-- @param v The Lua object / variable to be JSON encoded.
-- @return String containing the JSON encoding in internal Lua string format (i.e. not unicode)
function json.encode (v)
	-- Handle nil values
	if v==nil then
		return "null"
	end

	local vtype = type(v)

	-- Handle strings
	if vtype == 'string' then
		return '"' .. encodeString(v) .. '"'  -- Need to handle encoding in string
	end

	-- Handle booleans
	if vtype=='number' or vtype=='boolean' then
		return tostring(v)
	end

	-- Handle tables
	if vtype=='table' then
		local rval = {}
		-- Consider arrays separately
		local bArray, maxCount = isArray(v)
		if bArray then
			for i = 1,maxCount do
				table.insert(rval, json.encode(v[i]))
			end
		else		-- An object, not an array
			for i,j in pairs(v) do
				if isEncodable(i) and isEncodable(j) then
					table.insert(rval, '"' .. encodeString(i) .. '":' .. json.encode(j))
				end
			end
		end
		if bArray then
			return '[' .. table.concat(rval,',') ..']'
		else
			return '{' .. table.concat(rval,',') .. '}'
		end
	end

	-- Handle null values
	if vtype=='function' and v==null then
		return 'null'
	end

	assert(false,'encode attempt to encode unsupported type ' .. vtype .. ':' .. tostring(v))
end


--- Decodes a JSON string and returns the decoded value as a Lua data structure / value.
-- @param s The string to scan.
-- @return The object that was scanned, as a Lua table / string / number / boolean or nil.
json.decode = VFS.Include("libs/json.lua").decode

function json.loadFile(fileName)
	if not VFS.FileExists(fileName) then
		return {}
	end
	local data
	xpcall(
		function()
			data = json.decode(VFS.LoadFile(fileName))
		end,
		function(err)
			Spring.Log("json", LOG.ERROR, err)
			Spring.Log("json", LOG.ERROR, debug.traceback(err))
		end
	)
	return data or {}, (data and true) or false
end

--- The null function allows one to specify a null value in an associative array (which is otherwise
-- discarded if you set the value with 'nil' in Lua. Simply set t = { first=json.null }
function null()
	return null -- so json.null() will also return null ;-)
end
-----------------------------------------------------------------------------
-- Internal, PRIVATE functions.
-- Following a Python-like convention, I have prefixed all these 'PRIVATE'
-- functions with an underscore.
-----------------------------------------------------------------------------

--- Encodes a string to be JSON-compatible.
-- This just involves back-quoting inverted commas, back-quotes and newlines, I think ;-)
-- @param s The string to return as a JSON encoded (i.e. backquoted string)
-- @return The string appropriately escaped.
function encodeString(s)
	s = string.gsub(s,'\\','\\\\')
	s = string.gsub(s,'"','\\"')
	s = string.gsub(s,"'","\\'")
	s = string.gsub(s,'\n','\\n')
	s = string.gsub(s,'\t','\\t')
	return s
end

-- Determines whether the given Lua type is an array or a table / dictionary.
-- We consider any table an array if it has indexes 1..n for its n items, and no
-- other data in the table.
-- I think this method is currently a little 'flaky', but can't think of a good way around it yet...
-- @param t The table to evaluate as an array
-- @return boolean, number True if the table can be represented as an array, false otherwise. If true,
-- the second returned value is the maximum
-- number of indexed elements in the array.
function isArray(t)

--
-- CA modification (to reduce the size of the strings -> save network bandwidth)
--
	local array_count = #t
	local table_count = 0
	for _ in pairs(t) do
		table_count = table_count + 1
	end
	return (array_count == table_count), array_count

--[[
  -- Next we count all the elements, ensuring that any non-indexed elements are not-encodable
  -- (with the possible exception of 'n')
  local maxIndex = 0
  for k,v in base.pairs(t) do
	if (base.type(k)=='number' and math.floor(k)==k and 1<=k) then	-- k,v is an indexed pair
	  if (not isEncodable(v)) then return false end	-- All array elements must be encodable
	  maxIndex = math.max(maxIndex,k)
	else
	  if (k=='n') then
		if v ~= table.getn(t) then return false end  -- False if n does not hold the number of elements
	  else -- Else of (k=='n')
		if isEncodable(v) then return false end
	  end  -- End of (k~='n')
	end -- End of k,v not an indexed pair
  end  -- End of loop across all pairs
  return true, maxIndex
--]]
end

--- Determines whether the given Lua object / table / variable can be JSON encoded. The only
-- types that are JSON encodable are: string, boolean, number, nil, table and json.null.
-- In this implementation, all other types are ignored.
-- @param o The object to examine.
-- @return boolean True if the object should be JSON encoded, false if it should be ignored.
function isEncodable(o)
	local t = type(o)
	return (t=='string' or t=='boolean' or t=='number' or t=='nil' or t=='table') or (t=='function' and o==null)
end

