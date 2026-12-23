-- src/engine/sprite_collider.lua
-- Sistema de Colisión por Polígonos Convexos (Estilo Unity)

local evol = require("src.engine.evol")
local SpriteCollider = {}

-- Trace directed pixel edges. Transparent holes have the opposite winding
-- from the exterior. Vertex contacts can have more than one outgoing edge.
local function trace(image, threshold, x0, y0, width, height)
    local mask, edges, outgoing = {}, {}, {}
    local stride = width + 1
    local function key(x, y) return y * stride + x end
    local function solid(x, y)
        return x >= 0 and x < width and y >= 0 and y < height and mask[key(x, y)]
    end
    local function edge(x, y, nx, ny)
        local origin, target = key(x, y), key(nx, ny)
        if outgoing[origin] then return false end
        outgoing[origin] = target
        edges[#edges + 1] = origin
        return true
    end
    for y = 0, height - 1 do
        for x = 0, width - 1 do
            local _, _, _, alpha = image:getPixel(x0 + x, y0 + y)
            mask[key(x, y)] = alpha >= threshold
        end
    end
    for y = 0, height - 1 do
        for x = 0, width - 1 do
            if solid(x, y) then
                if not solid(x, y - 1) and not edge(x, y, x + 1, y) then return nil end
                if not solid(x + 1, y) and not edge(x + 1, y, x + 1, y + 1) then return nil end
                if not solid(x, y + 1) and not edge(x + 1, y + 1, x, y + 1) then return nil end
                if not solid(x - 1, y) and not edge(x, y + 1, x, y) then return nil end
            end
        end
    end
    local loops = {}
    for _, start in ipairs(edges) do
        if outgoing[start] then
            local points, current = {}, start
            repeat
                points[#points + 1] = { x = current % stride, y = math.floor(current / stride) }
                local nextPoint = outgoing[current]
                if not nextPoint then return nil end
                outgoing[current], current = nil, nextPoint
            until current == start
            local flat, area = {}, 0
            for i, b in ipairs(points) do
                local a, c = points[(i - 2) % #points + 1], points[i % #points + 1]
                area = area + b.x * c.y - b.y * c.x
                if (b.x - a.x) * (c.y - b.y) ~= (b.y - a.y) * (c.x - b.x) then
                    flat[#flat + 1] = b.x
                    flat[#flat + 1] = b.y
                end
            end
            loops[#loops + 1] = { points = flat, hole = area < 0 }
        end
    end
    return loops
end

function SpriteCollider.getOutline(imageData, threshold)
    local width, height = imageData:getDimensions()
    local points = {}
    for y = 0, height - 1 do
        for x = 0, width - 1 do
            local _, _, _, a = imageData:getPixel(x, y)
            if (a or 0) >= threshold then
                local isEdge = false
                if x == 0 or x == width - 1 or y == 0 or y == height - 1 then
                    isEdge = true
                else
                    local _, _, _, a_up = imageData:getPixel(x, y-1)
                    local _, _, _, a_down = imageData:getPixel(x, y+1)
                    local _, _, _, a_left = imageData:getPixel(x-1, y)
                    local _, _, _, a_right = imageData:getPixel(x+1, y)
                    if a_up < threshold or a_down < threshold or a_left < threshold or a_right < threshold then
                        isEdge = true
                    end
                end
                if isEdge then table.insert(points, {x = x, y = y}) end
            end
        end
    end
    return points
end

function SpriteCollider.fromImageData(imageData, opts)
    opts = opts or {}
    local threshold = opts.threshold or 0.5
    local width, height = imageData:getDimensions()
    local boxes = {}
    local active = {}
    for rowY = 0, height - 1 do
        local runs = {}
        local runStart, runLen = nil, 0
        for colX = 0, width - 1 do
            local _, _, _, a = imageData:getPixel(colX, rowY)
            if (a or 0) >= threshold then
                if runStart == nil then runStart, runLen = colX, 1
                else runLen = runLen + 1 end
            else
                if runStart then table.insert(runs, {x = runStart, w = runLen}) runStart, runLen = nil, 0 end
            end
        end
        if runStart then table.insert(runs, {x = runStart, w = runLen}) end
        local kept = {}
        local matched = {}
        for _, e in ipairs(active) do
            local idx = nil
            for j = 1, #runs do
                if not matched[j] and runs[j].x == e.x and runs[j].w == e.w then idx = j; break end
            end
            if idx then
                matched[idx] = true
                e.h = e.h + 1
                table.insert(kept, e)
            else
                table.insert(boxes, {x = e.x, y = e.y, w = e.w, h = e.h})
            end
        end
        active = kept
        for j, r in ipairs(runs) do
            if not matched[j] then table.insert(active, {x = r.x, w = r.w, h = 1, y = rowY}) end
        end
    end
    for _, e in ipairs(active) do table.insert(boxes, {x = e.x, y = e.y, w = e.w, h = e.h}) end
    return boxes
end

function SpriteCollider.attach(body, imageDataOrPath, options)
    options = options or {}
    local data = type(imageDataOrPath) == "string" and evol.image.newImageData(imageDataOrPath) or imageDataOrPath
    local boxes = SpriteCollider.fromImageData(data, options)
    if #boxes == 0 then return nil end
    local scale = options.scale or 1
    local width, height = data:getDimensions()
    local offX = options.offsetX or -width * scale / 2
    local offY = options.offsetY or -height * scale / 2
    local fixtures = {}
    for _, box in ipairs(boxes) do
        local bx, by, bw, bh = box.x * scale + offX, box.y * scale + offY, box.w * scale, box.h * scale
        if bw > 0 and bh > 0 then
            local fixture = evol.physics.newFixture(body,
                evol.physics.newRectangleShape(bx + bw / 2, by + bh / 2, bw, bh), options.density or 1)
            if options.friction then fixture:setFriction(options.friction) end
            if options.restitution then fixture:setRestitution(options.restitution) end
            fixture:setSensor(options.sensor == true)
            fixture:setFilterData(options.categoryBits or 1, options.maskBits or 0xFFFF, options.groupIndex or 0)
            if options.data then fixture:setUserData(options.data) end
            table.insert(fixtures, fixture)
        end
    end
    return fixtures[1]
end

function SpriteCollider.attachConvexMesh(body, imageDataOrPath, options)
    options = options or {}
    local data = type(imageDataOrPath) == "string" and evol.image.newImageData(imageDataOrPath) or imageDataOrPath
    local mesh = SpriteCollider.buildConvexMesh(data, options)
    local scale = options.scale or 1
    assert(scale > 0 and scale < math.huge, "Invalid collider scale")
    local offsetX = options.offsetX or -(options.pivotX or 0) * scale
    local offsetY = options.offsetY or -(options.pivotY or 0) * scale
    -- Prepare all shapes before mutating the body.
    local shapes = {}
    for _, piece in ipairs(mesh.pieces) do
        local points = {}
        for i = 1, #piece, 2 do
            points[i] = piece[i] * scale + offsetX
            points[i + 1] = piece[i + 1] * scale + offsetY
        end
        shapes[#shapes + 1] = evol.physics.newPolygonShape(unpack(points))
    end
    local fixtures = {}
    for _, shape in ipairs(shapes) do
        local fixture = evol.physics.newFixture(body, shape, options.density or 1)
        if options.friction then fixture:setFriction(options.friction) end
        if options.restitution then fixture:setRestitution(options.restitution) end
        fixture:setSensor(options.sensor == true)
        fixture:setFilterData(options.categoryBits or 1, options.maskBits or 0xFFFF, options.groupIndex or 0)
        if options.data ~= nil then fixture:setUserData(options.data) end
        fixtures[#fixtures + 1] = fixture
    end
    return fixtures[1], fixtures, mesh
end

local function cross(a, b, c)
    return (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
end

local function distanceToSegment(p, a, b)
    local dx, dy = b.x - a.x, b.y - a.y
    local t = math.max(0, math.min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / (dx * dx + dy * dy)))
    return math.sqrt((p.x - a.x - t * dx)^2 + (p.y - a.y - t * dy)^2)
end

local function intersects(a, b, c, d)
    return math.max(a.x, b.x) >= math.min(c.x, d.x) and math.max(c.x, d.x) >= math.min(a.x, b.x)
        and math.max(a.y, b.y) >= math.min(c.y, d.y) and math.max(c.y, d.y) >= math.min(a.y, b.y)
        and cross(a, b, c) * cross(a, b, d) <= 0 and cross(c, d, a) * cross(c, d, b) <= 0
end

local function simplify(points, tolerance)
    local vertices = {}
    for i = 1, #points, 2 do
        vertices[#vertices + 1] = { x = points[i], y = points[i + 1], removed = {} }
    end
    local index = 1
    while index <= #vertices and #vertices > 3 do
        local n = #vertices
        local a, b, c = vertices[(index - 2) % n + 1], vertices[index], vertices[index % n + 1]
        -- Cut inward only. Concave corners and gaps never gain solid area.
        local allowed = cross(a, b, c) >= 0 and distanceToSegment(b, a, c) <= tolerance
        for _, edge in ipairs({ a.removed, b.removed }) do
            for _, point in ipairs(edge) do
                if distanceToSegment(point, a, c) > tolerance then allowed = false; break end
            end
            if not allowed then break end
        end
        if allowed then
            for i, d in ipairs(vertices) do
                local e = vertices[i % n + 1]
                if d ~= a and d ~= c and e ~= a and e ~= c and intersects(a, c, d, e) then
                    allowed = false
                    break
                end
                -- A chord through a nonadjacent vertex is also invalid.
                if d ~= a and d ~= b and d ~= c and distanceToSegment(d, a, c) == 0 then
                    allowed = false
                    break
                end
            end
        end
        if allowed then
            a.removed[#a.removed + 1] = b
            for _, point in ipairs(b.removed) do a.removed[#a.removed + 1] = point end
            b.removed = nil
            table.remove(vertices, index)
            index = math.max(1, index - 1)
        else
            index = index + 1
        end
    end
    local flat = {}
    for _, point in ipairs(vertices) do
        flat[#flat + 1] = point.x
        flat[#flat + 1] = point.y
    end
    return flat
end

local function sharedUnion(a, b)
    for i = 1, #a, 2 do
        local nextA = (i + 1) % #a + 1
        for j = 1, #b, 2 do
            local nextB = (j + 1) % #b + 1
            if a[i] == b[nextB] and a[i + 1] == b[nextB + 1]
                and a[nextA] == b[j] and a[nextA + 1] == b[j + 1] then
                local vertices = {}
                for k = 0, #a / 2 - 1 do
                    local at = (nextA - 1 + k * 2) % #a + 1
                    vertices[#vertices + 1] = { x = a[at], y = a[at + 1] }
                end
                for k = 1, #b / 2 - 2 do
                    local at = (nextB - 1 + k * 2) % #b + 1
                    vertices[#vertices + 1] = { x = b[at], y = b[at + 1] }
                end
                local flat = {}
                for k, point in ipairs(vertices) do
                    local turn = cross(vertices[(k - 2) % #vertices + 1], point, vertices[k % #vertices + 1])
                    if turn < 0 then return nil end
                    if turn > 0 then
                        flat[#flat + 1] = point.x
                        flat[#flat + 1] = point.y
                    end
                end
                if #flat >= 6 and #flat <= 16 and evol.math.isConvex(flat) then return flat end
                return nil
            end
        end
    end
end

local function mergePieces(pieces)
    local i = 1
    while i <= #pieces do
        local joined = false
        for j = i + 1, #pieces do
            local union = sharedUnion(pieces[i], pieces[j])
            if union then
                pieces[i] = union
                table.remove(pieces, j)
                joined = true
                break
            end
        end
        if not joined then i = i + 1 end
    end
end

function SpriteCollider.buildConvexMesh(image, options)
    options = options or {}
    local imageWidth, imageHeight = image:getDimensions()
    local rect = options.rect or { x = 0, y = 0, w = imageWidth, h = imageHeight }
    local x, y, w, h = rect.x, rect.y, rect.w, rect.h
    assert(x >= 0 and y >= 0 and w > 0 and h > 0
        and x + w <= imageWidth and y + h <= imageHeight
        and x % 1 == 0 and y % 1 == 0 and w % 1 == 0 and h % 1 == 0, "Invalid collider rectangle")
    local threshold = options.threshold or 0.5
    assert(threshold > 0 and threshold <= 1, "Invalid alpha threshold")
    local tolerance = options.tolerance or 0
    assert(tolerance >= 0 and tolerance < math.huge, "Invalid contour tolerance")
    local loops = trace(image, threshold, x, y, w, h)
    local pieces, fallback = {}, not loops
    for _, loop in ipairs(loops or {}) do
        local points = tolerance > 0 and simplify(loop.points, tolerance) or loop.points
        if loop.hole then fallback = true; break end
        if #points <= 16 and evol.math.isConvex(points) then
            pieces[#pieces + 1] = points
        else
            local ok, triangles = pcall(evol.math.triangulate, points)
            if not ok or #triangles ~= #points / 2 - 2 then fallback = true; break end
            for _, triangle in ipairs(triangles) do pieces[#pieces + 1] = triangle end
        end
    end
    if fallback then
        -- Exact cover for holes and ambiguous diagonal contacts.
        local crop = image
        if x ~= 0 or y ~= 0 or w ~= imageWidth or h ~= imageHeight then
            crop = evol.image.newImageData(w, h)
            crop:paste(image, 0, 0, x, y, w, h)
        end
        pieces = {}
        for _, box in ipairs(SpriteCollider.fromImageData(crop, { threshold = threshold })) do
            local l, t, r, b = box.x, box.y, box.x + box.w, box.y + box.h
            pieces[#pieces + 1] = { l, t, r, t, r, b, l, b }
        end
        if crop ~= image then crop:release() end
    end
    local sourcePieces = #pieces
    if not fallback and options.merge ~= false then mergePieces(pieces) end
    return { contours = loops or {}, pieces = pieces, exactCover = fallback, sourcePieces = sourcePieces }
end

return SpriteCollider
