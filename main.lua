function love.load()
    love.math.setRandomSeed(os.time())
    cols, rows = 4, 4
    local w, h = love.graphics.getDimensions()
    ox, oy = 16, 66
    rw, rh = (w - 32) / cols, (h - oy - 16) / rows
    wt, dw = 10, math.min(rw, rh) * 0.50
    local sz, sp = math.min(rw, rh) * 0.14, math.min(rw, rh) * 1.65

    sfxFiles = {
        pickup = {"sfx/pickup.wav", "pickup.wav"},
        heal = {"sfx/heal.wav", "heal.wav"},
        ghost = {"sfx/ghost.wav", "ghost.wav"},
        chase = {"sfx/chase.wav", "chase.wav"},
        death = {"sfx/death.wav", "death.wav"}
    }
    sounds, soundSourceLabel = {}, {}
    loadSfxBank()

    bgm, bgmLoaded = nil, false
    loadBgm()

    player = {x = ox + rw + (rw - sz) / 2, y = oy + rh + (rh - sz) / 2, size = sz, baseSpeed = sp, speed = sp, hasMeds = false, fx = 1, fy = 0, dashCd = 4.0, dashTimer = 0, dashTime = 0}

    walls = {}
    for gx = 0, cols - 1 do
        for gy = 0, rows - 1 do
            local x0, y0 = ox + gx * rw, oy + gy * rh
            if gy == 0 then table.insert(walls, {x = x0, y = y0, w = rw, h = wt})
            else local g = x0 + (rw - dw) / 2; table.insert(walls, {x = x0, y = y0, w = g - x0, h = wt}); table.insert(walls, {x = g + dw, y = y0, w = x0 + rw - g - dw, h = wt}) end
            if gy == rows - 1 then table.insert(walls, {x = x0, y = y0 + rh - wt, w = rw, h = wt})
            else local g = x0 + (rw - dw) / 2; table.insert(walls, {x = x0, y = y0 + rh - wt, w = g - x0, h = wt}); table.insert(walls, {x = g + dw, y = y0 + rh - wt, w = x0 + rw - g - dw, h = wt}) end
            if gx == 0 then table.insert(walls, {x = x0, y = y0, w = wt, h = rh})
            else local g = y0 + (rh - dw) / 2; table.insert(walls, {x = x0, y = y0, w = wt, h = g - y0}); table.insert(walls, {x = x0, y = g + dw, w = wt, h = y0 + rh - g - dw}) end
            if gx == cols - 1 then table.insert(walls, {x = x0 + rw - wt, y = y0, w = wt, h = rh})
            else local g = y0 + (rh - dw) / 2; table.insert(walls, {x = x0 + rw - wt, y = y0, w = wt, h = g - y0}); table.insert(walls, {x = x0 + rw - wt, y = g + dw, w = wt, h = y0 + rh - g - dw}) end
        end
    end

    local pats = {"check", "stripes", "tiles", "dots"}
    rooms = {}
    for gx = 0, cols - 1 do
        for gy = 0, rows - 1 do
            table.insert(rooms, {r = love.math.random(12, 27) / 100, g = love.math.random(15, 27) / 100, b = love.math.random(15, 29) / 100, pat = pats[love.math.random(#pats)]})
        end
    end

    medsDelivered, saved, drain, sanity = 0, 0, 4.5, 100
    gameOver, paused, reason = false, false, ""
    clockTime, chasePulseTimer = 0, 0
    decoyTimer, chaseTimer = love.math.random(18, 28), love.math.random(10, 20)
    patients, decoys, followers, props = {}, {}, {}, {}
    meds = nil

    makeProps(); spawnPatient(); spawnDecoy(); spawnMeds()
end

function loadBgm()
    if not (love.filesystem and love.audio and love.audio.newSource) then return end
    local paths = {"music/background.wav", "background.wav"}
    for _, p in ipairs(paths) do
        if love.filesystem.getInfo(p) then
            local ok, src = pcall(love.audio.newSource, p, "stream")
            if ok and src then
                bgm, bgmLoaded = src, true
                pcall(function() src:setLooping(true); src:setVolume(0.55); src:play() end)
                return
            end
        end
    end
end

function syncBgm()
    if not bgm then return end
    pcall(function()
        if gameOver then bgm:stop()
        elseif paused then bgm:setVolume(0.18); if not bgm:isPlaying() then bgm:play() end
        else bgm:setVolume(0.55); if not bgm:isPlaying() then bgm:play() end end
    end)
end

function makeTone(freq, dur)
    if not love.sound or not love.audio or not love.audio.newSource then return nil end
    local rate, n = 22050, math.max(1, math.floor(22050 * dur))
    local ok, sd = pcall(love.sound.newSoundData, n, rate, 16, 1)
    if not ok or not sd then return nil end
    for i = 0, n - 1 do sd:setSample(i, math.sin(2 * math.pi * freq * (i / rate)) * 0.4 * (1 - i / n)) end
    local okSrc, src = pcall(love.audio.newSource, sd, "static")
    return okSrc and src or nil
end

function loadSfxBank()
    sounds, soundSourceLabel = {}, {}
    if love.filesystem and love.audio and love.audio.newSource then
        for k, list in pairs(sfxFiles) do
            for _, p in ipairs(list) do
                if love.filesystem.getInfo(p) then
                    local ok, src = pcall(love.audio.newSource, p, "static")
                    if ok and src then sounds[k], soundSourceLabel[k] = src, p; break end
                end
            end
        end
    end
    local fb = {pickup = {784, 0.11}, heal = {988, 0.16}, ghost = {220, 0.24}, chase = {165, 0.20}, death = {110, 0.45}}
    for k, f in pairs(fb) do if not sounds[k] then sounds[k], soundSourceLabel[k] = makeTone(f[1], f[2]), "fallback" end end
end

function playSfx(k)
    local src = sounds[k]
    if not src then return end
    pcall(function() if src.clone then local c = src:clone(); c:setVolume(1.0); c:play() else src:stop(); src:setVolume(1.0); src:play() end end)
end

function loseGame(msg)
    if not gameOver then
        gameOver, paused, reason = true, false, msg
        syncBgm()
        playSfx("death")
    end
end

function hit(a, b)
    return a.x < b.x + (b.w or b.size) and a.x + (a.w or a.size) > b.x and a.y < b.y + (b.h or b.size) and a.y + (a.h or a.size) > b.y
end

function roomOccupied(gx, gy)
    local rx1, ry1 = gx + 1, gy + 1
    for _, p in ipairs(patients) do if p.rx == rx1 and p.ry == ry1 then return true end end
    for _, dg in ipairs(decoys) do if dg.rx == rx1 and dg.ry == ry1 then return true end end
    if meds and not meds.taken and meds.rx == rx1 and meds.ry == ry1 then return true end
    return false
end

function safeSpot(rx, ry, px, py, pw, ph)
    local cx, cy = rx + rw / 2, ry + rh / 2
    local dHalf, edge = dw * 0.65 + math.max(pw, ph) * 0.6, wt + math.max(pw, ph) * 0.6 + 8
    if math.abs(px + pw / 2 - cx) < dHalf and (py < ry + edge or py + ph > ry + rh - edge) then return false end
    if math.abs(py + ph / 2 - cy) < dHalf and (px < rx + edge or px + pw > rx + rw - edge) then return false end
    local box = {x = px - 6, y = py - 6, w = pw + 12, h = ph + 12}
    for _, w in ipairs(walls) do if hit(box, w) then return false end end
    for _, pr in ipairs(props) do if hit(box, pr) then return false end end
    return true
end

function makeProps()
    props = {}
    local kinds = {"bed", "iv", "cart", "crate"}
    for gx = 0, cols - 1 do
        for gy = 0, rows - 1 do
            local rx, ry = ox + gx * rw, oy + gy * rh
            local cx, cy = rx + rw / 2, ry + rh / 2
            for _ = 1, love.math.random(2, 4) do
                local k = kinds[love.math.random(#kinds)]
                local pw = (k == "bed" or k == "cart") and math.min(rw * 0.22, 34) or math.min(rw * 0.13, 20)
                local ph = (k == "bed") and math.min(rh * 0.14, 22) or math.min(rh * 0.13, 20)
                for _ = 1, 20 do
                    local minX, minY = math.floor(rx + wt + 8), math.floor(ry + wt + 16)
                    local px, py = love.math.random(minX, math.max(minX, math.floor(rx + rw - wt - pw - 8))), love.math.random(minY, math.max(minY, math.floor(ry + rh - wt - ph - 8)))
                    local nearC = math.abs(px + pw / 2 - cx) < rw * 0.22 and math.abs(py + ph / 2 - cy) < rh * 0.22
                    local nearD = (math.abs(px + pw / 2 - cx) < dw * 0.85 and (py < ry + wt * 3 or py + ph > ry + rh - wt * 3)) or (math.abs(py + ph / 2 - cy) < dw * 0.85 and (px < rx + wt * 3 or px + pw > rx + rw - wt * 3))
                    if not nearC and not nearD then
                        local ok = true
                        for _, o in ipairs(props) do if hit({x = px - 6, y = py - 6, w = pw + 12, h = ph + 12}, o) then ok = false; break end end
                        if ok then table.insert(props, {x = px, y = py, w = pw, h = ph, kind = k}); break end
                    end
                end
            end
        end
    end
end

function pickFreeRoom(sz)
    local free = {}
    for gx = 0, cols - 1 do for gy = 0, rows - 1 do if not roomOccupied(gx, gy) then table.insert(free, {gx = gx, gy = gy}) end end end
    if #free == 0 then return nil end
    local cell = free[love.math.random(#free)]
    local rx, ry = ox + cell.gx * rw, oy + cell.gy * rh
    for _ = 1, 60 do
        local pad = wt + 14
        local minX, minY = math.floor(rx + pad), math.floor(ry + pad + 8)
        local x, y = love.math.random(minX, math.max(minX, math.floor(rx + rw - pad - sz))), love.math.random(minY, math.max(minY, math.floor(ry + rh - pad - sz)))
        if safeSpot(rx, ry, x, y, sz, sz) then return x, y, cell.gx + 1, cell.gy + 1 end
    end
    return rx + (rw - sz) / 2, ry + (rh - sz) / 2, cell.gx + 1, cell.gy + 1
end

function spawnPatient()
    local sz = math.min(rw, rh) * 0.19
    local x, y, rx, ry = pickFreeRoom(sz)
    if x then table.insert(patients, {x = x, y = y, rx = rx, ry = ry, size = sz, hp = 100, maxHp = 100}) end
end

function spawnDecoy()
    if #decoys >= 3 then return end
    local sz = math.min(rw, rh) * 0.19
    local x, y, rx, ry = pickFreeRoom(sz)
    if x then table.insert(decoys, {x = x, y = y, rx = rx, ry = ry, size = sz, hp = 85, maxHp = 100}) end
end

function spawnFollower()
    local sz = math.min(rw, rh) * 0.15
    local gx, gy = love.math.random(0, cols - 1), love.math.random(0, rows - 1)
    table.insert(followers, {x = ox + gx * rw + (rw - sz) / 2, y = oy + gy * rh + (rh - sz) / 2, rx = gx + 1, ry = gy + 1, size = sz, speed = player.baseSpeed * 0.72})
end

function spawnMeds()
    local sz = math.min(rw, rh) * 0.12
    local x, y, rx, ry = pickFreeRoom(sz)
    meds = x and {x = x, y = y, rx = rx, ry = ry, size = sz, taken = false} or nil
    player.hasMeds = false
end

function blocked(ent)
    for _, w in ipairs(walls) do if hit(ent, w) then return true end end
    for _, pr in ipairs(props) do if hit(ent, pr) then return true end end
    return false
end

function love.keypressed(k)
    if gameOver then if k == "r" then love.load() end; return end
    if k == "p" or k == "escape" then paused = not paused; syncBgm(); return end
    if paused then if k == "return" then paused = false; syncBgm() elseif k == "r" then love.load() end; return end
    if (k == "lshift" or k == "rshift") and player.dashTimer <= 0 then player.dashTime, player.dashTimer = 0.16, player.dashCd end
end

function love.update(dt)
    if gameOver then if love.keyboard.isDown("r") then love.load() end; return end
    if paused then syncBgm(); return end
    syncBgm()

    clockTime = clockTime + dt
    player.dashTimer, player.dashTime = math.max(0, player.dashTimer - dt), math.max(0, player.dashTime - dt)
    if (not meds or meds.taken) and not player.hasMeds then spawnMeds() end

    chaseTimer = chaseTimer - dt
    if chaseTimer <= 0 then chaseTimer = love.math.random(10, 20); spawnFollower(); playSfx("chase"); chasePulseTimer = 4.5 end

    decoyTimer = decoyTimer - dt
    if decoyTimer <= 0 then decoyTimer = love.math.random(18, 28); if #decoys < 2 then spawnDecoy(); playSfx("ghost") end end

    if #followers > 0 then
        chasePulseTimer = chasePulseTimer - dt
        if chasePulseTimer <= 0 then playSfx("chase"); chasePulseTimer = 5.0 end
    else chasePulseTimer = 0 end

    local mx, my = 0, 0
    if love.keyboard.isDown("left", "a") then mx = mx - 1 end
    if love.keyboard.isDown("right", "d") then mx = mx + 1 end
    if love.keyboard.isDown("up", "w") then my = my - 1 end
    if love.keyboard.isDown("down", "s") then my = my + 1 end
    if mx ~= 0 or my ~= 0 then local n = math.sqrt(mx * mx + my * my); player.fx, player.fy = mx / n, my / n end

    local dx, dy, spd = mx, my, player.speed
    if player.dashTime > 0 then dx, dy, spd = player.fx, player.fy, player.speed * 2.8
    elseif dx ~= 0 and dy ~= 0 then dx, dy = dx * 0.7071, dy * 0.7071 end

    local oxp, oyp = player.x, player.y
    player.x = player.x + dx * spd * dt; if blocked(player) then player.x = oxp end
    player.y = player.y + dy * spd * dt; if blocked(player) then player.y = oyp end

    for _, fg in ipairs(followers) do
        local vx, vy = (player.x + player.size / 2) - (fg.x + fg.size / 2), (player.y + player.size / 2) - (fg.y + fg.size / 2)
        local d = math.sqrt(vx * vx + vy * vy)
        if d > 2 then fg.x = fg.x + (vx / d) * fg.speed * dt; fg.y = fg.y + (vy / d) * fg.speed * dt end
    end

    if meds and not meds.taken and hit(player, meds) then meds.taken, player.hasMeds = true, true; playSfx("pickup") end

    for _, p in ipairs(patients) do
        p.hp = p.hp - drain * dt
        if p.hp <= 0 then p.hp = 0; loseGame("Flatlined in Room (" .. p.rx .. "," .. p.ry .. ")!"); return end
    end

    if player.hasMeds then
        for i = #decoys, 1, -1 do
            if hit(player, decoys[i]) then
                table.remove(decoys, i); player.hasMeds, meds = false, nil
                sanity = math.max(0, sanity - 20); playSfx("ghost")
                if sanity <= 0 then loseGame("You medicated a GHOST and lost your mind!") end
                spawnDecoy(); spawnMeds(); return
            end
        end
        for i = #patients, 1, -1 do
            if hit(player, patients[i]) then
                table.remove(patients, i)
                medsDelivered = medsDelivered + 1
                followers, decoys = {}, {}
                chasePulseTimer = 0
                playSfx("heal")
                if medsDelivered % 3 == 0 then
                    spawnPatient(); spawnDecoy(); saved = saved + 1
                    local ex = math.max(0, saved - 4)
                    drain = 4.5 + ex * 1.4 + ex * ex * 0.25
                    player.speed = player.baseSpeed + saved * (math.min(rw, rh) * 0.14)
                elseif #patients == 0 then
                    spawnPatient()
                end
                spawnMeds(); break
            end
        end
    end
end

function drawArrow(px, py, tx, ty, r, g, b)
    local a, d = math.atan2(ty - py, tx - px), 34
    love.graphics.setColor(r, g, b)
    love.graphics.polygon("fill", px + math.cos(a) * d, py + math.sin(a) * d, px + math.cos(a - 2.4) * (d - 12), py + math.sin(a - 2.4) * (d - 12), px + math.cos(a + 2.4) * (d - 12), py + math.sin(a + 2.4) * (d - 12))
end

function love.draw()
    love.graphics.clear(0.08, 0.10, 0.14)
    local w, h = love.graphics.getDimensions()
    local idx = 1
    for gx = 0, cols - 1 do
        for gy = 0, rows - 1 do
            local st, x0, y0 = rooms[idx], ox + gx * rw, oy + gy * rh
            love.graphics.setColor(st.r, st.g, st.b); love.graphics.rectangle("fill", x0, y0, rw, rh)
            love.graphics.setColor(math.min(1, st.r + 0.05), math.min(1, st.g + 0.05), math.min(1, st.b + 0.05))
            if st.pat == "check" then
                for px = x0 + wt, x0 + rw - wt - 4, 22 do for py = y0 + wt, y0 + rh - wt - 4, 22 do if (math.floor((px - x0) / 22) + math.floor((py - y0) / 22)) % 2 == 0 then love.graphics.rectangle("fill", px, py, 18, 18) end end end
            elseif st.pat == "stripes" then
                for px = x0 + wt, x0 + rw - wt, 22 do love.graphics.rectangle("fill", px, y0 + wt, 6, rh - wt * 2) end
            elseif st.pat == "tiles" then
                for px = x0 + wt + 22, x0 + rw - wt, 22 do love.graphics.line(px, y0 + wt, px, y0 + rh - wt) end
                for py = y0 + wt + 22, y0 + rh - wt, 22 do love.graphics.line(x0 + wt, py, x0 + rw - wt, py) end
            else
                for px = x0 + wt + 10, x0 + rw - wt - 6, 22 do for py = y0 + wt + 10, y0 + rh - wt - 6, 22 do love.graphics.circle("fill", px, py, 2.5) end end
            end
            love.graphics.setColor(0.85, 0.9, 0.96, 0.45); love.graphics.print((gx + 1) .. "," .. (gy + 1), x0 + wt + 4, y0 + wt + 2)
            idx = idx + 1
        end
    end

    for _, pr in ipairs(props) do
        if pr.kind == "bed" then love.graphics.setColor(0.88, 0.9, 0.94); love.graphics.rectangle("fill", pr.x, pr.y, pr.w, pr.h); love.graphics.setColor(0.25, 0.58, 0.85); love.graphics.rectangle("fill", pr.x + pr.w * 0.35, pr.y + 2, pr.w * 0.62, pr.h - 4)
        elseif pr.kind == "iv" then love.graphics.setColor(0.75, 0.78, 0.82); love.graphics.circle("fill", pr.x + pr.w / 2, pr.y + pr.h / 2, 5)
        elseif pr.kind == "cart" then love.graphics.setColor(0.72, 0.76, 0.8); love.graphics.rectangle("fill", pr.x, pr.y, pr.w, pr.h)
        else love.graphics.setColor(0.58, 0.42, 0.25); love.graphics.rectangle("fill", pr.x, pr.y, pr.w, pr.h) end
    end

    love.graphics.setColor(0.52, 0.58, 0.68)
    for _, wall in ipairs(walls) do love.graphics.rectangle("fill", wall.x, wall.y, wall.w, wall.h) end

    local bw = math.max(22, rw * 0.22)
    for _, p in ipairs(patients) do
        love.graphics.setColor(0.2, 0.65, 0.95); love.graphics.rectangle("fill", p.x, p.y, p.size, p.size)
        local bx = p.x + p.size / 2 - bw / 2
        love.graphics.setColor(0.15, 0.15, 0.15); love.graphics.rectangle("fill", bx, p.y - 10, bw, 5)
        love.graphics.setColor(0.2, 0.9, 0.4); love.graphics.rectangle("fill", bx, p.y - 10, bw * (p.hp / p.maxHp), 5)
    end

    local bobD, sh = math.sin(clockTime * 6) * 2, 0.62 + 0.18 * math.sin(clockTime * 8)
    for _, dg in ipairs(decoys) do
        love.graphics.setColor(0.52, 0.84, 1.0, sh); love.graphics.rectangle("fill", dg.x, dg.y + bobD, dg.size, dg.size)
        love.graphics.setColor(0.92, 0.82, 1.0, 0.9); love.graphics.rectangle("line", dg.x, dg.y + bobD, dg.size, dg.size)
        love.graphics.print("?", dg.x + dg.size * 0.35, dg.y + bobD - 14)
        local bx = dg.x + dg.size / 2 - bw / 2
        love.graphics.setColor(0.15, 0.15, 0.15, 0.8); love.graphics.rectangle("fill", bx, dg.y + bobD - 10, bw, 4)
        love.graphics.setColor(0.65, 0.55, 0.95, 0.85); love.graphics.rectangle("fill", bx, dg.y + bobD - 10, bw * (dg.hp / dg.maxHp), 4)
    end

    for _, fg in ipairs(followers) do
        local bob = math.sin(clockTime * 8) * 2.5
        love.graphics.setColor(0.85, 0.38, 0.55, 0.82); love.graphics.rectangle("fill", fg.x, fg.y + bob, fg.size, fg.size)
        love.graphics.setColor(1.0, 0.9, 0.35)
        love.graphics.circle("fill", fg.x + fg.size * 0.32, fg.y + fg.size * 0.38 + bob, 2.2)
        love.graphics.circle("fill", fg.x + fg.size * 0.68, fg.y + fg.size * 0.38 + bob, 2.2)
    end

    if meds and not meds.taken then love.graphics.setColor(0.2, 0.95, 0.5); love.graphics.rectangle("fill", meds.x, meds.y, meds.size, meds.size) end

    local cx, cy = player.x + player.size / 2, player.y + player.size / 2
    if not player.hasMeds and meds and not meds.taken then drawArrow(cx, cy, meds.x + meds.size / 2, meds.y + meds.size / 2, 0.2, 0.95, 0.5)
    elseif player.hasMeds and patients[1] then
        local low = patients[1]
        for _, p in ipairs(patients) do if p.hp < low.hp then low = p end end
        drawArrow(cx, cy, low.x + low.size / 2, low.y + low.size / 2, 0.3, 0.75, 1.0)
    end

    love.graphics.setColor(1, 1, 1); love.graphics.rectangle("fill", player.x, player.y, player.size, player.size)
    love.graphics.setColor(0.9, 0.2, 0.2)
    love.graphics.rectangle("fill", cx - 2, player.y + 4, 4, player.size - 8)
    love.graphics.rectangle("fill", player.x + 4, cy - 2, player.size - 8, 4)

    love.graphics.setColor(0, 0, 0, 0.8); love.graphics.rectangle("fill", 16, 10, w - 32, 46)
    love.graphics.setColor(1, 1, 1); love.graphics.print(string.format("Meds: %d (+PT %d) | Saved: %d | Chase: %d (%.0fs) | %s | [P]", medsDelivered, 3 - (medsDelivered % 3), saved, #followers, math.max(0, chaseTimer), bgmLoaded and "bgm" or "no bgm"), 24, 14)
    love.graphics.setColor(0.4, 1, 0.7); love.graphics.print(player.hasMeds and "CARRYING MEDS -> Heal REAL patient!" or (meds and string.format("MEDS (%d,%d) [%s]", meds.rx, meds.ry, soundSourceLabel.pickup) or "NO FREE ROOM FOR MEDS"), 24, 35)

    local sx = math.max(250, w - 430)
    love.graphics.setColor(0.2, 0.2, 0.25); love.graphics.rectangle("fill", sx, 35, 95, 12)
    love.graphics.setColor(0.75, 0.35, 0.95); love.graphics.rectangle("fill", sx, 35, 95 * (sanity / 100), 12)
    love.graphics.setColor(1, 1, 1); love.graphics.rectangle("line", sx, 35, 95, 12); love.graphics.print("SAN " .. sanity, sx + 100, 34)

    local ratio, dx = 1 - (player.dashTimer / player.dashCd), math.max(380, w - 250)
    love.graphics.setColor(0.2, 0.2, 0.25); love.graphics.rectangle("fill", dx, 35, 110, 12)
    love.graphics.setColor(ratio >= 1 and 1.0 or 0.45, ratio >= 1 and 0.8 or 0.55, ratio >= 1 and 0.2 or 0.75); love.graphics.rectangle("fill", dx, 35, 110 * ratio, 12)
    love.graphics.setColor(1, 1, 1); love.graphics.rectangle("line", dx, 35, 110, 12); love.graphics.print(ratio >= 1 and "DASH [SHIFT]" or string.format("%.1fs", player.dashTimer), dx + 116, 34)

    if paused and not gameOver then
        love.graphics.setColor(0.03, 0.05, 0.08, 0.84); love.graphics.rectangle("fill", 0, 0, w, h)
        local bw2, bh2 = math.min(420, w - 60), 180
        local bx2, by2 = (w - bw2) / 2, (h - bh2) / 2
        love.graphics.setColor(0.11, 0.15, 0.21, 0.96); love.graphics.rectangle("fill", bx2, by2, bw2, bh2)
        love.graphics.setColor(0.35, 0.75, 0.95); love.graphics.rectangle("line", bx2, by2, bw2, bh2)
        love.graphics.setColor(1, 1, 1); love.graphics.print("GAME PAUSED", bx2 + 24, by2 + 22)
        love.graphics.setColor(0.75, 0.82, 0.9); love.graphics.print("[P]/[Esc]/[Enter] Resume | [R] Restart", bx2 + 24, by2 + 64)
        love.graphics.setColor(0.45, 0.95, 0.7); love.graphics.print(string.format("Meds: %d  Saved: %d  Sanity: %d", medsDelivered, saved, sanity), bx2 + 24, by2 + 115)
    elseif gameOver then
        love.graphics.setColor(0.06, 0.02, 0.03, 0.9); love.graphics.rectangle("fill", 0, 0, w, h)
        local bw2, bh2 = math.min(480, w - 50), 210
        local bx2, by2 = (w - bw2) / 2, (h - bh2) / 2
        love.graphics.setColor(0.16, 0.06, 0.08, 0.97); love.graphics.rectangle("fill", bx2, by2, bw2, bh2)
        love.graphics.setColor(0.95, 0.25, 0.3); love.graphics.rectangle("line", bx2, by2, bw2, bh2)
        love.graphics.setColor(1, 0.28, 0.32); love.graphics.print("YOU LOST", bx2 + 24, by2 + 20)
        love.graphics.setColor(1, 1, 1); love.graphics.print(reason, bx2 + 24, by2 + 56)
        love.graphics.setColor(0.85, 0.9, 0.95); love.graphics.print(string.format("Meds: %d | Saved: %d | SAN: %d | Drain: %.1f/s", medsDelivered, saved, sanity, drain), bx2 + 24, by2 + 98)
        love.graphics.setColor(0.4, 1, 0.7); love.graphics.print("Press R to restart", bx2 + 24, by2 + 155)
    end
end
