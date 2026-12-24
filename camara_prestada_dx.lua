-- name: Cámara Prestada DX
-- description: v0.2.0 - Camara con direccion real del jugador, visor/monitor para el dueno, zoom, temblor, modo caos, tripode con grieta y robo.

-- ================= CONFIGURACIÓN Y ESTADO GLOBAL =================
local gCamOwner = -1
local gMode = "lakitu"         -- "player" | "tripod" | "lakitu"
local gTripodPos = { x = 0, y = 0, z = 0 }
local gTripodYaw = 0
local gTripodFallen = false
local gTripodCrackTimer = 0
local gActive = false
local gLastMsg = ""
local gMsgTimer = 0

-- Ajustes locales del jugador
local gOwnerPreview = false    -- true = el dueno ve la toma de la camara en vez de su vista normal
local gCamDistance = 420
local gCamHeight = 170
local gShakeTimer = 0
local gChaosTimer = 0

gGlobalSyncTable.camOwner = -1
gGlobalSyncTable.camMode = "lakitu"
gGlobalSyncTable.tripodX = 0
gGlobalSyncTable.tripodY = 0
gGlobalSyncTable.tripodZ = 0
gGlobalSyncTable.tripodYaw = 0
gGlobalSyncTable.tripodFallen = false
gGlobalSyncTable.crackTimer = 0
gGlobalSyncTable.lastMsg = ""
gGlobalSyncTable.msgTimer = 0
gGlobalSyncTable.chaosEnabled = false

-- ================= UTILIDADES =================
local function show_global_msg(text, frames)
    gGlobalSyncTable.lastMsg = text
    gGlobalSyncTable.msgTimer = frames or 120
end

local function count_active_players()
    local count = 0
    for i = 0, MAX_PLAYERS - 1 do
        if gNetworkPlayers[i].connected then
            count = count + 1
        end
    end
    return count
end

local function get_player_by_global_index(globalIdx)
    for i = 0, MAX_PLAYERS - 1 do
        if gNetworkPlayers[i].connected and gNetworkPlayers[i].globalIndex == globalIdx then
            return gMarioStates[i], gNetworkPlayers[i]
        end
    end
    return nil, nil
end

local function vec_dist(x1, y1, z1, x2, y2, z2)
    local dx = x2 - x1
    local dy = y2 - y1
    local dz = z2 - z1
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

local function angle_to_rad(a)
    return (a / 65536.0) * math.pi * 2.0
end

local function trigger_shake(frames)
    if frames > gShakeTimer then
        gShakeTimer = frames
    end
end

-- ================= LÓGICA PRINCIPAL =================
local function on_update()
    local players = count_active_players()
    gActive = (players >= 2)

    local npLocal = gNetworkPlayers[0]

    if gShakeTimer > 0 then
        gShakeTimer = gShakeTimer - 1
    end

    if network_is_server() then
        if not gActive then
            if gGlobalSyncTable.camOwner ~= -1 then
                gGlobalSyncTable.camOwner = -1
                gGlobalSyncTable.camMode = "lakitu"
                gGlobalSyncTable.tripodFallen = false
                gGlobalSyncTable.chaosEnabled = false
            end
        else
            if gGlobalSyncTable.camOwner == -1 then
                for i = 0, MAX_PLAYERS - 1 do
                    if gNetworkPlayers[i].connected and gNetworkPlayers[i].globalIndex ~= npLocal.globalIndex then
                        gGlobalSyncTable.camOwner = gNetworkPlayers[i].globalIndex
                        gGlobalSyncTable.camMode = "player"
                        show_global_msg(gNetworkPlayers[i].name .. " ahora lleva la camara!", 120)
                        break
                    end
                end
            end

            if gGlobalSyncTable.crackTimer > 0 then
                gGlobalSyncTable.crackTimer = gGlobalSyncTable.crackTimer - 1
            end
            if gGlobalSyncTable.msgTimer > 0 then
                gGlobalSyncTable.msgTimer = gGlobalSyncTable.msgTimer - 1
            end

            -- Modo Caos: cambia de dueño cada ~7 segundos
            if gGlobalSyncTable.chaosEnabled then
                gChaosTimer = gChaosTimer + 1
                if gChaosTimer >= 210 then
                    gChaosTimer = 0
                    local connected = {}
                    for i = 0, MAX_PLAYERS - 1 do
                        if gNetworkPlayers[i].connected then
                            table.insert(connected, gNetworkPlayers[i])
                        end
                    end
                    if #connected >= 2 then
                        local pick = connected[math.random(1, #connected)]
                        gGlobalSyncTable.camOwner = pick.globalIndex
                        gGlobalSyncTable.camMode = "player"
                        gGlobalSyncTable.tripodFallen = false
                        gGlobalSyncTable.tripodYaw = math.random(0, 65535)
                        show_global_msg("CAOS! Ahora " .. pick.name .. " tiene la camara!", 120)
                    end
                end
            else
                gChaosTimer = 0
            end

            local ownerM = get_player_by_global_index(gGlobalSyncTable.camOwner)
            if ownerM == nil then
                gGlobalSyncTable.camOwner = -1
                gGlobalSyncTable.camMode = "lakitu"
                show_global_msg("El camarografo se desconecto. Volviendo a Lakitu!", 120)
            else
                if gGlobalSyncTable.camMode == "player" and ownerM.pos.y < ownerM.floorHeight - 800 then
                    gGlobalSyncTable.camMode = "lakitu"
                    show_global_msg("La camara se cayo al vacio! Respawn con Lakitu...", 150)
                end

                if gGlobalSyncTable.camMode == "tripod" and not gGlobalSyncTable.tripodFallen then
                    for i = 0, MAX_PLAYERS - 1 do
                        if gNetworkPlayers[i].connected then
                            local pm = gMarioStates[i]
                            local d = vec_dist(
                                pm.pos.x, pm.pos.y, pm.pos.z,
                                gGlobalSyncTable.tripodX, gGlobalSyncTable.tripodY, gGlobalSyncTable.tripodZ
                            )
                            local isMovingFast = pm.forwardVel > 24 or pm.hurtCounter > 0
                            if d < 140 and isMovingFast then
                                gGlobalSyncTable.tripodFallen = true
                                gGlobalSyncTable.crackTimer = 180
                                show_global_msg(pm.playerIndex == 0 and npLocal.name or gNetworkPlayers[i].name .. " tumbo el tripode!", 150)
                                break
                            end
                        end
                    end
                end
            end
        end
    end

    gCamOwner = gGlobalSyncTable.camOwner
    gMode = gGlobalSyncTable.camMode
    gTripodPos.x = gGlobalSyncTable.tripodX
    gTripodPos.y = gGlobalSyncTable.tripodY
    gTripodPos.z = gGlobalSyncTable.tripodZ
    gTripodYaw = gGlobalSyncTable.tripodYaw
    gTripodFallen = gGlobalSyncTable.tripodFallen
    gTripodCrackTimer = gGlobalSyncTable.crackTimer
    gLastMsg = gGlobalSyncTable.lastMsg
    gMsgTimer = gGlobalSyncTable.msgTimer
end

-- ================= CONTROL DE CÁMARA =================
local function compute_camera_transform(ownerM, targetM)
    local yawRad = angle_to_rad(ownerM.faceAngle.y)
    local forwardX = math.sin(yawRad)
    local forwardZ = math.cos(yawRad)

    local camX, camY, camZ, focusX, focusY, focusZ

    if gMode == "player" then
        -- Colocada ligeramente detrás/arriba del hombro mirando hacia donde mira el dueño
        camX = ownerM.pos.x - forwardX * (gCamDistance * 0.45)
        camY = ownerM.pos.y + gCamHeight
        camZ = ownerM.pos.z - forwardZ * (gCamDistance * 0.45)

        focusX = ownerM.pos.x + forwardX * gCamDistance
        focusY = ownerM.pos.y + 95
        focusZ = ownerM.pos.z + forwardZ * gCamDistance
    elseif gMode == "tripod" then
        local tYawRad = angle_to_rad(gTripodYaw)
        camX = gTripodPos.x
        camY = gTripodPos.y
        camZ = gTripodPos.z

        if gTripodFallen then
            camY = camY - 95
            focusX = camX + math.sin(tYawRad + 0.8) * 260
            focusY = camY - 70
            focusZ = camZ + math.cos(tYawRad + 0.8) * 260
        else
            focusX = camX + math.sin(tYawRad) * 500
            focusY = (targetM and targetM.pos.y + 80) or (camY - 20)
            focusZ = camZ + math.cos(tYawRad) * 500
        end
    end

    if gShakeTimer > 0 then
        local mag = 18
        camX = camX + math.random(-mag, mag)
        camY = camY + math.random(-mag, mag)
        camZ = camZ + math.random(-mag, mag)
    end

    return camX, camY, camZ, focusX, focusY, focusZ
end

local function on_mario_update(m)
    if m.playerIndex ~= 0 then return end
    if not gActive then
        camera_unfreeze()
        return
    end

    local npLocal = gNetworkPlayers[0]
    local isOwner = (npLocal.globalIndex == gCamOwner)

    -- Temblor si el jugador recibe daño o cae fuerte
    if m.hurtCounter > 0 or m.peakHeight - m.pos.y > 900 and m.vel.y < -50 then
        trigger_shake(14)
    end

    -- Zoom con D-Pad Arriba / Abajo
    if (m.controller.buttonPressed & U_JPAD) ~= 0 then
        gCamDistance = math.max(180, gCamDistance - 80)
        djui_chat_message_create("Zoom de camara: " .. gCamDistance)
    elseif (m.controller.buttonPressed & D_JPAD) ~= 0 then
        gCamDistance = math.min(900, gCamDistance + 80)
        djui_chat_message_create("Zoom de camara: " .. gCamDistance)
    end

    -- Botón R: el dueño alterna su visor para ver la toma de la cámara
    if isOwner and (m.controller.buttonPressed & R_TRIG) ~= 0 then
        gOwnerPreview = not gOwnerPreview
        djui_chat_message_create(gOwnerPreview and "Visor de camara: ON" or "Visor de camara: OFF")
    end

    -- Botón L: plantar o recoger trípode
    if isOwner and (m.controller.buttonPressed & L_TRIG) ~= 0 then
        if gMode == "player" then
            gGlobalSyncTable.camMode = "tripod"
            gGlobalSyncTable.tripodX = m.pos.x
            gGlobalSyncTable.tripodY = m.pos.y + 120
            gGlobalSyncTable.tripodZ = m.pos.z
            gGlobalSyncTable.tripodYaw = m.faceAngle.y
            gGlobalSyncTable.tripodFallen = false
            show_global_msg(npLocal.name .. " puso el tripode!", 120)
        elseif gMode == "tripod" then
            gGlobalSyncTable.camMode = "player"
            gGlobalSyncTable.tripodFallen = false
            gOwnerPreview = false
            show_global_msg(npLocal.name .. " recogio el tripode!", 90)
        end
    end

    -- Botón B: robar cámara cerca del dueño o del trípode
    if not isOwner and (m.controller.buttonPressed & B_BUTTON) ~= 0 then
        local ownerM = get_player_by_global_index(gCamOwner)
        local nearOwner = ownerM ~= nil and vec_dist(m.pos.x, m.pos.y, m.pos.z, ownerM.pos.x, ownerM.pos.y, ownerM.pos.z) < 190
        local nearTripod = (gMode == "tripod") and vec_dist(m.pos.x, m.pos.y, m.pos.z, gTripodPos.x, gTripodPos.y, gTripodPos.z) < 190

        if nearOwner or nearTripod then
            gGlobalSyncTable.camOwner = npLocal.globalIndex
            gGlobalSyncTable.camMode = "player"
            gGlobalSyncTable.tripodFallen = false
            trigger_shake(18)
            show_global_msg(npLocal.name .. " se robo la camara!", 120)
        end
    end

    local ownerM, ownerNP = get_player_by_global_index(gCamOwner)
    local shouldUseCustomCam = false

    if gMode ~= "lakitu" and ownerM ~= nil then
        local sameArea = (ownerNP.currLevelNum == npLocal.currLevelNum and ownerNP.currAreaIndex == npLocal.currAreaIndex)
        if sameArea then
            if not isOwner then
                local dist = vec_dist(m.pos.x, m.pos.y, m.pos.z, ownerM.pos.x, ownerM.pos.y, ownerM.pos.z)
                if dist <= 2400 then
                    shouldUseCustomCam = true
                end
            elseif gOwnerPreview then
                shouldUseCustomCam = true
            end
        end
    end

    if shouldUseCustomCam then
        local camX, camY, camZ, focusX, focusY, focusZ = compute_camera_transform(ownerM, m)
        camera_freeze()
        vec3f_set(gLakituState.pos, camX, camY, camZ)
        vec3f_set(gLakituState.focus, focusX, focusY, focusZ)
    else
        camera_unfreeze()
    end
end

-- ================= HUD, VISOR Y GRIETA =================
local function draw_crack_effect(w, h)
    djui_hud_set_color(255, 255, 255, 220)
    local cx = w * 0.5
    local cy = h * 0.5

    for i = -8, 8 do
        djui_hud_render_rect(cx + i * 24, cy + i * 14, 18, 3)
        djui_hud_render_rect(cx - i * 18, cy + i * 20, 14, 2)
    end
    djui_hud_render_rect(cx - 120, cy - 10, 80, 2)
    djui_hud_render_rect(cx + 35, cy - 55, 65, 2)
    djui_hud_render_rect(cx - 60, cy + 50, 75, 2)
    djui_hud_render_rect(cx + 20, cy + 30, 90, 2)

    djui_hud_set_color(180, 20, 20, 45)
    djui_hud_render_rect(0, 0, w, h)
end

local function draw_monitor_frame(w, h, isOwner)
    -- Marco tipo monitor / REC para que el dueño sienta que ve la cámara
    djui_hud_set_color(220, 30, 30, 220)
    djui_hud_render_rect(w - 130, 16, 12, 12)
    djui_hud_set_color(255, 255, 255, 240)
    djui_hud_print_text(isOwner and "REC (VISOR)" or "LIVE CAM", w - 112, 14, 0.55)

    -- Bordes sutiles de monitor
    djui_hud_set_color(255, 255, 255, 55)
    djui_hud_render_rect(24, 52, w - 48, 2)
    djui_hud_render_rect(24, h - 36, w - 48, 2)
end

local function on_hud_render()
    djui_hud_set_resolution(RESOLUTION_DJUI)
    local w = djui_hud_get_screen_width()
    local h = djui_hud_get_screen_height()
    local npLocal = gNetworkPlayers[0]
    local isOwner = (npLocal.globalIndex == gCamOwner)

    if gTripodCrackTimer > 0 then
        draw_crack_effect(w, h)
    end

    if gActive and gMode ~= "lakitu" and (not isOwner or gOwnerPreview) then
        draw_monitor_frame(w, h, isOwner)
    end

    djui_hud_set_font(FONT_NORMAL)

    local statusText = ""
    if not gActive then
        statusText = "Camara Prestada DX: Esperando 2do jugador..."
    else
        local _, ownerNP = get_player_by_global_index(gCamOwner)
        local ownerName = ownerNP and ownerNP.name or "Nadie"
        local chaosTag = gGlobalSyncTable.chaosEnabled and " [CAOS]" or ""
        if gMode == "lakitu" then
            statusText = "Camara: LAKITU | Dueno: " .. ownerName .. chaosTag
        elseif gMode == "player" then
            statusText = "Camara: " .. ownerName .. " (L: Tripode | R: Visor | B: Robar)" .. chaosTag
        elseif gMode == "tripod" then
            statusText = gTripodFallen and ("TRIPODE CAIDO (L: Levantar)" .. chaosTag) or ("TRIPODE ACTIVO" .. chaosTag)
        end
    end

    djui_hud_set_color(0, 0, 0, 140)
    djui_hud_render_rect(12, 12, djui_hud_measure_text(statusText) * 0.6 + 16, 28)
    djui_hud_set_color(255, 255, 255, 255)
    djui_hud_print_text(statusText, 20, 18, 0.6)

    if gMsgTimer > 0 and gLastMsg ~= "" then
        local scale = 0.75
        local tw = djui_hud_measure_text(gLastMsg) * scale
        djui_hud_set_color(0, 0, 0, 170)
        djui_hud_render_rect((w - tw) / 2 - 12, 56, tw + 24, 34)
        djui_hud_set_color(255, 220, 80, 255)
        djui_hud_print_text(gLastMsg, (w - tw) / 2, 64, scale)
    end
end

-- ================= COMANDOS =================
local function cmd_robar()
    if not gActive then
        djui_chat_message_create("Necesitas 2 jugadores para usar el mod.")
        return true
    end
    local npLocal = gNetworkPlayers[0]
    gGlobalSyncTable.camOwner = npLocal.globalIndex
    gGlobalSyncTable.camMode = "player"
    gGlobalSyncTable.tripodFallen = false
    show_global_msg(npLocal.name .. " se robo la camara!", 120)
    return true
end

local function cmd_pasar()
    if not gActive then return true end
    local npLocal = gNetworkPlayers[0]
    if npLocal.globalIndex ~= gCamOwner then
        djui_chat_message_create("No tienes la camara para pasarla.")
        return true
    end
    for i = 0, MAX_PLAYERS - 1 do
        if gNetworkPlayers[i].connected and gNetworkPlayers[i].globalIndex ~= npLocal.globalIndex then
            gGlobalSyncTable.camOwner = gNetworkPlayers[i].globalIndex
            gGlobalSyncTable.camMode = "player"
            gOwnerPreview = false
            show_global_msg(npLocal.name .. " le paso la camara a " .. gNetworkPlayers[i].name .. "!", 120)
            return true
        end
    end
    return true
end

local function cmd_visor()
    gOwnerPreview = not gOwnerPreview
    djui_chat_message_create(gOwnerPreview and "Visor activado." or "Visor desactivado.")
    return true
end

local function cmd_tripode()
    if not gActive then return true end
    local m = gMarioStates[0]
    local npLocal = gNetworkPlayers[0]
    if npLocal.globalIndex ~= gCamOwner then
        djui_chat_message_create("Solo el dueno puede poner el tripode.")
        return true
    end
    gGlobalSyncTable.camMode = "tripod"
    gGlobalSyncTable.tripodX = m.pos.x
    gGlobalSyncTable.tripodY = m.pos.y + 120
    gGlobalSyncTable.tripodZ = m.pos.z
    gGlobalSyncTable.tripodYaw = m.faceAngle.y
    gGlobalSyncTable.tripodFallen = false
    show_global_msg(npLocal.name .. " puso el tripode!", 120)
    return true
end

local function cmd_lakitu()
    gGlobalSyncTable.camMode = "lakitu"
    gGlobalSyncTable.tripodFallen = false
    gOwnerPreview = false
    show_global_msg("Camara cambiada a Lakitu!", 100)
    return true
end

local function cmd_caos()
    if not network_is_server() then
        djui_chat_message_create("Solo el host puede activar o desactivar /caos.")
        return true
    end
    gGlobalSyncTable.chaosEnabled = not gGlobalSyncTable.chaosEnabled
    show_global_msg(gGlobalSyncTable.chaosEnabled and "MODO CAOS ACTIVADO!" or "Modo caos desactivado.", 140)
    return true
end

-- ================= HOOKS =================
hook_event(HOOK_UPDATE, on_update)
hook_event(HOOK_MARIO_UPDATE, on_mario_update)
hook_event(HOOK_ON_HUD_RENDER, on_hud_render)

hook_chat_command("robar", "Roba la camara a otro jugador", cmd_robar)
hook_chat_command("pasar", "Pasa la camara a otro jugador", cmd_pasar)
hook_chat_command("visor", "Alterna la vista de camara para el dueno", cmd_visor)
hook_chat_command("tripode", "Coloca la camara como tripode", cmd_tripode)
hook_chat_command("lakitu", "Cambia la vista a Lakitu", cmd_lakitu)
hook_chat_command("caos", "Activa/desactiva cambio aleatorio de camara (host)", cmd_caos)
