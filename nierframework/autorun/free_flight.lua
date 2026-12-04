-- Free Flight (NierFramework mod). Work in progress.
-- F9 = toggle flight (player + partner). While flying: W/A/S/D move relative to the camera, Space = up, Ctrl = down,
-- Alt = faster. The partner gets on with the game's own Pl0000.setBuddyFlightUnit and is eased toward a wing spot
-- (behind-right of you); when you land it lands too and is put next to you a moment later.
local SPEED, BOOST = 18.0, 2.5
local WING_BACK, WING_SIDE, WING_UP, WING_EASE = 7.0, 4.0, 1.5, 2.5 -- metres, metres, metres, 1/s
local VK = {W = 0x57, A = 0x41, S = 0x53, D = 0x44, SPACE = 0x20, CTRL = 0x11, ALT = 0x12, F9 = 0x78}
local held, toggle, flying, last_t, landing = {}, false, false, nil, nil
local pos = nil -- our own position while flying: the game's plane movement (W = up...) is overwritten every tick
local landing_until = 0

nier.on_input(function(msg, wparam)
    if msg == 0x100 or msg == 0x104 then
        held[wparam] = true
        if wparam == VK.F9 then toggle = true end
    elseif msg == 0x101 or msg == 0x105 then
        held[wparam] = nil
    end
end)

local function take_off(p)
    local ok = p:set_flying(true)
    if not ok then nier.log("FLY get on failed") return end
    local partner = nier.player.partner()
    if partner then
        local pok, err = pcall(p.call, p, "Pl0000.setBuddyFlightUnit")
        nier.log("FLY partner on (setBuddyFlightUnit)", pok and "ok" or err)
    end
    nier.player.block_movement(true)
    flying, last_t = true, nil
    local x, y, z = p:get_position()
    pos = x and {x, y, z} or nil
    nier.log("FLY on")
end

local function land(p)
    nier.player.block_movement(false)
    p:set_flying(false)
    flying = false
    landing = nier.time() + 0.3 -- take the partner off its ship (retried) and put it next to the player
    landing_until = nier.time() + 4
    nier.log("FLY off")
end

nier.on_update(function()
    local p = nier.get_player_entity()
    if not p then return end
    if toggle then
        toggle = false
        if flying then land(p) else take_off(p) end
    end
    if landing and nier.time() >= landing then
        local partner = nier.player.partner()
        local ship = partner and partner:get_flight_unit()
        if partner and ship then
            local ok = partner:set_flying(false)
            nier.log(string.format("FLY partner %X still on ship %X: set_flying(false) -> %s", partner.handle, ship.handle, tostring(ok)))
            landing = nier.time() + 0.3
            if nier.time() > landing_until then landing = nil nier.log("FLY partner: gave up") end
        else
            landing = nil
            if partner then
                local x, y, z = p:get_position()
                partner:set_position(x + 2, y, z + 2)
                partner:set_action(0)
                nier.log(string.format("FLY partner %X placed next to the player", partner.handle))
            else
                nier.log("FLY no partner found when landing")
            end
        end
    end
    if not flying then return end
    if not p:get_flight_unit() then land(p) return end -- the game took the ship away

    local now = nier.time()
    local dt = last_t and math.min(now - last_t, 0.1) or 0
    last_t = now
    if nier.game.is_paused() then held = {} return end

    local cam = nier.camera.get()
    if not cam then return end
    local fx, fz = cam.target.x - cam.position.x, cam.target.z - cam.position.z
    local len = math.sqrt(fx * fx + fz * fz)
    if len < 1e-4 then return end
    fx, fz = fx / len, fz / len
    local rx, rz = -fz, fx

    local mx, my, mz = 0, 0, 0
    if held[VK.W] then mx, mz = mx + fx, mz + fz end
    if held[VK.S] then mx, mz = mx - fx, mz - fz end
    if held[VK.D] then mx, mz = mx + rx, mz + rz end
    if held[VK.A] then mx, mz = mx - rx, mz - rz end
    if held[VK.SPACE] then my = my + 1 end
    if held[VK.CTRL] then my = my - 1 end
    local step = SPEED * (held[VK.ALT] and BOOST or 1) * dt
    if not pos then local x0, y0, z0 = p:get_position() pos = {x0, y0, z0} end
    pos[1], pos[2], pos[3] = pos[1] + mx * step, pos[2] + my * step, pos[3] + mz * step
    local x, y, z = pos[1], pos[2], pos[3]
    p:set_position(x, y, z) -- every tick: only our keys move the ship

    -- partner: eased toward a wing spot instead of glued to the player
    local partner = nier.player.partner()
    if partner and partner:get_flight_unit() then
        local tx, ty, tz = x - fx * WING_BACK + rx * WING_SIDE, y + WING_UP, z - fz * WING_BACK + rz * WING_SIDE
        local px, py, pz = partner:get_position()
        if px then
            local k = math.min(WING_EASE * dt, 1)
            local d2 = (tx - px) ^ 2 + (ty - py) ^ 2 + (tz - pz) ^ 2
            if d2 > 60 * 60 then k = 1 end -- far away (teleport, loading): snap
            partner:set_position(px + (tx - px) * k, py + (ty - py) * k, pz + (tz - pz) * k)
        end
    end
end)
