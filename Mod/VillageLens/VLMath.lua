VLMath = {}
-- Split into 16-bit limbs to avoid rounding on double-only Lua.
function VLMath.step(s)
  local lo=s%65536
  local hi=math.floor((s%4294967296)/65536)
  local x=20077*lo+12345
  return x%65536+65536*((math.floor(x/65536)+16838*lo+20077*hi)%65536)
end
function VLMath.offset(a,b,limit)
  if not a or not b then return nil end
  for i=0,limit do
    if a%4294967296==b%4294967296 then return i end
    a=VLMath.step(a)
  end
end
function VLMath.pick(rows)
  local out,seen={},{}
  for _,r in ipairs(rows) do
    if r.label and not seen[r.label] then
      seen[r.label]=true
      out[#out+1]=r
    end
  end
  return out
end
