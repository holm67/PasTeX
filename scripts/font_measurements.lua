-- SPDX-License-Identifier: GPL-3.0-or-later
-- Optical measurements in 2^-20 em units for the bundled Latin Modern outlines.
kpse.set_program_name("luatex")
local pack = string.pack
local function measure(name)
  local font = assert(font.read_tfm(name, 1048576), name)
  local dim = font.parameters
  local cells = {pack(">i4i4i4i4i4i4i4", dim.slant, dim.space, dim.space_stretch,
                       dim.space_shrink, dim.x_height, dim.quad, dim.extra_space)}
  local pairs, rows, kerns, index = {}, {}, {}, {}
  for code = 0, 255 do
    local ch = font.characters[code]
    local row = {}
    if ch and (ch.kerns or ch.ligatures) then
      for next = 0, 255 do
        local lig = ch.ligatures and ch.ligatures[next]
        local kern = ch.kerns and ch.kerns[next]
        if lig and lig.type == 0 then
          row[#row + 1] = pack(">BI2", next, lig.char)
        elseif kern and kern ~= 0 then
          if not index[kern] then
            index[kern] = #kerns
            kerns[#kerns + 1] = pack(">i4", kern)
          end
          row[#row + 1] = pack(">BI2", next, 32768 + index[kern])
        end
      end
    end
    local key, start = table.concat(row), 65535
    if #row > 0 then
      if not rows[key] then
        rows[key] = #pairs
        for i, value in ipairs(row) do
          pairs[#pairs + 1] = string.char(i == #row and 128 or 0) .. value
        end
      end
      start = rows[key]
    end
    ch = ch or {}
    cells[#cells + 1] = pack(">i4i4i4i4I2", ch.width or 0, ch.height or 0,
                              ch.depth or 0, ch.italic or 0, start)
  end
  return table.concat(cells) .. pack(">I2I2", #pairs, #kerns)
         .. table.concat(pairs) .. table.concat(kerns)
end

for name in io.lines() do
  local file = assert(io.open("ptx-" .. name .. ".ptm", "wb"))
  file:write(measure(name))
  file:close()
end
