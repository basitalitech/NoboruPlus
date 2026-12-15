---@class Image
Image = {}
Image.__index = Image

local ffi_ok, ffi = pcall(require, "ffi")
local imageHandleType
if ffi_ok and ffi then
	local ok = pcall(ffi.cdef, "typedef struct NPImageHandle { uint32_t img; uint32_t mem; } NPImageHandle;")
	if ok then
		local ok2, ct = pcall(ffi.typeof, "NPImageHandle")
		if ok2 then
			imageHandleType = ct
		end
	end
end

---Variable to count used memory by textures
local textureMemoryUsed = 0

local function finalizerFn(h)
	if h.img ~= 0 then
		pcall(Graphics.freeImage, h.img)
		textureMemoryUsed = math.max(0, textureMemoryUsed - h.mem)
		h.img = 0
		h.mem = 0
	end
end

---@param image integer
---@param minFilter integer|nil
---@param magFilter integer|nil
---@return Image|nil
function Image:new(image, minFilter, magFilter)
	if not image then
		return nil
	end
	local w = Graphics.getImageWidth(image) or 0
	local h = Graphics.getImageHeight(image) or 0
	local mem = bit32.band(w + 7, bit32.bnot(7)) * h * 4 + 1024
	local p = {
		e = image,
		Width = w,
		Height = h,
		Memory = mem,
		Type = "image"
	}
	if minFilter then
		Graphics.setImageFilters(image, minFilter, magFilter or minFilter)
	end
	textureMemoryUsed = textureMemoryUsed + mem
	if imageHandleType and type(image) == "number" then
		local ok, handle = pcall(imageHandleType, image, mem)
		if ok and handle then
			ffi.gc(handle, finalizerFn)
			p._handle = handle
		end
	end
	return setmetatable(p, self)
end

---Free image safely (no Console.write inside __gc, detaches finalizer)
function Image:free()
	if not self.e then
		return
	end
	if self._handle then
		ffi.gc(self._handle, nil)
		self._handle.img = 0
		self._handle.mem = 0
		self._handle = nil
	end
	Graphics.freeImage(self.e)
	self.e = nil
	self.Type = "table"
	textureMemoryUsed = math.max(0, textureMemoryUsed - (self.Memory or 0))
	self.Memory = 0
end

---Get used memory by textures
function GetGPUMemoryUsed()
	return textureMemoryUsed
end
