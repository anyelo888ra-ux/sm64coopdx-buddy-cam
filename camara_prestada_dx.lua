-- name: Cámara Prestada DX
-- description: v0.3.1 - HUD limpio sin bugs, visor activo para todos al iniciar, respawn al caer del mapa, tripode con grieta y bloqueo de camara.

-- ================= ESTADO GLOBAL =================
local gCamOwner = -1
local gMode = "lakitu"         -- "player" | "tripod" | "lakitu"
local gTripodPos = { x = 0, y = 0, z = 0 }
local gTripodYaw = 0
local gTripodFallen = false
local gTripodCrackTimer = 0
local gActive = false
local gLastMsg = ""
local gMsgTimer = 0

-- Ajustes locales
local gCamDistance = 420
local gCamHeight = 170
local gShakeTimer = 0
local gChaosTimer = 0
local gViewerEnabled = true    -- Activo para todos desde el inicio (sin depender de R)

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
gGlobalSyncTable.lockCam = true

-- ================= UTILIDADES =================
local function show_global_msg(text, frames)
    gGlobalSyncTable.lastMsg = string.sub(text, 1, 48)
    gGlobalSyncTable.msgTimer = frames or 110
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
                        show_global_msg("Camara activa: " .. gNetworkPlayers[i].name, 120)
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
                        show_global_msg("CAOS! Camara: " .. pick.name, 110)
                    end
                end
            else
                gChaosTimer = 0
            end

            local ownerM = get_player_by_global_index(gGlobalSyncTable.camOwner)
            if ownerM == nil then
                gGlobalSyncTable.camOwner = -1
                gGlobalSyncTable.camMode = "lakitu"
                show_global_msg("Camarografo desconectado. Lakitu", 120)
            else
                -- Respawn limpio al caer del mapa / vacío
                if ownerM.pos.y < -3000 then
                    mario_set_forward_vel(ownerM, 0)
                    vec3f_set(ownerM.pos, 0, 1200, 0)
                    gGlobalSyncTable.camMode = "player"
                    gGlobalSyncTable.tripodFallen = false
                    show_global_msg("Respawn por caida del mapa!", 130)
                end

                -- Detectar si tumban el trípode
                if gGlobalSyncTable.camMode == "tripod" and not gGlobalSyncTable.tripodFallen then
                    for i = 0, MAX_PLAYERS - 1 do
                        if gNetworkPlayers[i].connected then
                            local pm = gMarioStates[i]
                            local d = vec_dist(
                                pm.pos.x, pm.pos.y, pm.pos.z,
                                gGlobalSyncTable.tripodX, gGlobalSyncTable.tripodY, gGlobalSyncTable.tripodZ
                            )
                            if d < 140 and (pm.forwardVel > 24 or pm.hurtCounter > 0) then
                                gGlobalSyncTable.tripodFallen = true
                                gGlobalSyncTable.crackTimer = 180
                                show_global_msg("Tripode tumbado! Lente agrietado", 140)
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

-- ================= CÁMARA =================
local function compute_camera_transform(ownerM, targetM)
    local yawRad = angle_to_rad(ownerM.faceAngle.y)
    local forwardX = math.sin(yawRad)
    local forwardZ = math.cos(yawRad)

    local camX, camY, camZ, focusX, focusY, focusZ

    if gMode == "player" then
        camX = ownerM.pos.x - forwardX * (gCamDistance * 0.45)
        camY = ownerM.pos.y + gCamHeight
        camZ = ownerM.pos.z - forwardZ * (gCamDistance * 0.45)

        focusX = ownerM.pos.x + forwardX * gCamDistance
        focusY = ownerM.pos.y + 95
        focusZ = ownerM.pos.z + forwardZ * gCamDistance
    else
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
        local mag = 16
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

    if m.hurtCounter > 0 then
        trigger_shake(14)
    end

    -- Zoom con D-Pad Arriba / Abajo
    if (m.controller.buttonPressed & U_JPAD) ~= 0 then
        gCamDistance = math.max(180, gCamDistance - 80)
    elseif (m.controller.buttonPressed & D_JPAD) ~= 0 then
        gCamDistance = math.min(900, gCamDistance + 80)
    end

    -- L: plantar o levantar trípode (solo dueño)
    if isOwner and (m.controller.buttonPressed & L_TRIG) ~= 0 then
        if gMode == "player" then
            gGlobalSyncTable.camMode = "tripod"
            gGlobalSyncTable.tripodX = m.pos.x
            gGlobalSyncTable.tripodY = m.pos.y + 120
            gGlobalSyncTable.tripodZ = m.pos.z
            gGlobalSyncTable.tripodYaw = m.faceAngle.y
            gGlobalSyncTable.tripodFallen = false
            show_global_msg("Tripode colocado", 100)
        elseif gMode == "tripod" then
            gGlobalSyncTable.camMode = "player"
            gGlobalSyncTable.tripodFallen = false
            show_global_msg("Tripode recogido", 90)
        end
    end

    -- B: robar cámara cerca del dueño o trípode
    if not isOwner and (m.controller.buttonPressed & B_BUTTON) ~= 0 then
        local ownerM = get_player_by_global_index(gCamOwner)
        local nearOwner = ownerM ~= nil and vec_dist(m.pos.x, m.pos.y, m.pos.z, ownerM.pos.x, ownerM.pos.y, ownerM.pos.z) < 190
        local nearTripod = (gMode == "tripod") and vec_dist(m.pos.x, m.pos.y, m.pos.z, gTripodPos.x, gTripodPos.y, gTripodPos.z) < 190

        if nearOwner or nearTripod then
            gGlobalSyncTable.camOwner = npLocal.globalIndex
            gGlobalSyncTable.camMode = "player"
            gGlobalSyncTable.tripodFallen = false
            trigger_shake(16)
            show_global_msg("Camara robada por " .. string.sub(npLocal.name, 1, 14), 110)
        end
    end

    local ownerM, ownerNP = get_player_by_global_index(gCamOwner)
    local shouldUseCustomCam = false

    if gViewerEnabled and gMode ~= "lakitu" and ownerM ~= nil then
        local sameArea = (ownerNP.currLevelNum == npLocal.currLevelNum and ownerNP.currAreaIndex == npLocal.currAreaIndex)
        if sameArea then
            if not isOwner then
                local dist = vec_dist(m.pos.x, m.pos.y, m.pos.z, ownerM.pos.x, ownerM.pos.y, ownerM.pos.z)
                if dist <= 2600 then
                    shouldUseCustomCam = true
                end
            else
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

-- ================= HUD LIMPIO Y GRIETA =================
local function draw_crack_effect(w, h)
    djui_hud_set_color(255, 255, 255, 210)
    local cx = w * 0.5
    local cy = h * 0.5
    for i = -6, 6 do
        djui_hud_render_rect(cx + i * 20, cy + i * 12, 14, 2)
        djui_hud_render_rect(cx - i * 15, cy + i * 16, 12, 2)
    end
end

local function on_hud_render()
    djui_hud_set_resolution(RESOLUTION_DJUI)
    local w = djui_hud_get_screen_width()

    if gTripodCrackTimer > 0 then
        draw_crack_effect(w, djui_hud_get_screen_height())
    end

    -- Indicador discreto arriba a la derecha (sin tapar estrellas ni FPS)
    if gActive and gViewerEnabled and gMode ~= "lakitu" then
        djui_hud_set_color(220, 30, 30, 210)
        djui_hud_render_rect(w - 26, 16, 10, 10)
    end

    -- Mensaje corto centrado debajo de la zona de vida/estrellas
    if gMsgTimer > 0 and gLastMsg ~= "" then
        local scale = 0.42
        local boxW = math.min(w * 0.45, 260)
        local boxX = (w - boxW) * 0.5
        djui_hud_set_font(FONT_NORMAL)
        djui_hud_set_color(0, 0, 0, 150)
        djui_hud_render_rect(boxX, 94, boxW, 18)
        djui_hud_set_color(255, 230, 100, 255)
        djui_hud_print_text(gLastMsg, boxX + 6, 98, scale)
    end
end

-- ================= COMANDOS =================
local function cmd_robar()
    if not gActive then return true end
    local npLocal = gNetworkPlayers[0]
    gGlobalSyncTable.camOwner = npLocal.globalIndex
    gGlobalSyncTable.camMode = "player"
    gGlobalSyncTable.tripodFallen = false
    show_global_msg("Camara robada por " .. string.sub(npLocal.name, 1, 14), 110)
    return true
end

local function cmd_pasar()
    if not gActive then return true end
    local npLocal = gNetworkPlayers[0]
    if npLocal.globalIndex ~= gCamOwner then return true end
    for i = 0, MAX_PLAYERS - 1 do
        if gNetworkPlayers[i].connected and gNetworkPlayers[i].globalIndex ~= npLocal.globalIndex then
            gGlobalSyncTable.camOwner = gNetworkPlayers[i].globalIndex
            gGlobalSyncTable.camMode = "player"
            show_global_msg("Camara pasada a " .. string.sub(gNetworkPlayers[i].name, 1, 14), 110)
            return true
        end
    end
    return true
end

local function cmd_tripode()
    if not gActive then return true end
    local m = gMarioStates[0]
    local npLocal = gNetworkPlayers[0]
    if npLocal.globalIndex ~= gCamOwner then return true end
    gGlobalSyncTable.camMode = "tripod"
    gGlobalSyncTable.tripodX = m.pos.x
    gGlobalSyncTable.tripodY = m.pos.y + 120
    gGlobalSyncTable.tripodZ = m.pos.z
    gGlobalSyncTable.tripodYaw = m.faceAngle.y
    gGlobalSyncTable.tripodFallen = false
    show_global_msg("Tripode colocado", 100)
    return true
end

local function cmd_visor()
    gViewerEnabled = not gViewerEnabled
    return true
end

local function cmd_bloquear()
    if not network_is_server() then return true end
    gGlobalSyncTable.lockCam = not gGlobalSyncTable.lockCam
    show_global_msg(gGlobalSyncTable.lockCam and "Camara bloqueada" or "Camara desbloqueada", 100)
    return true
end

local function cmd_lakitu()
    if gGlobalSyncTable.lockCam and not network_is_server() then
        return true
    end
    gGlobalSyncTable.camMode = "lakitu"
    gGlobalSyncTable.tripodFallen = false
    show_global_msg("Camara en Lakitu", 90)
    return true
end

local function cmd_caos()
    if not network_is_server() then return true end
    gGlobalSyncTable.chaosEnabled = not gGlobalSyncTable.chaosEnabled
    show_global_msg(gGlobalSyncTable.chaosEnabled and "CAOS ON" or "CAOS OFF", 110)
    return true
end

-- ================= HOOKS =================
hook_event(HOOK_UPDATE, on_update)
hook_event(HOOK_MARIO_UPDATE, on_mario_update)
hook_event(HOOK_ON_HUD_RENDER, on_hud_render)

hook_chat_command("robar", "Roba la camara", cmd_robar)
hook_chat_command("pasar", "Pasa la camara", cmd_pasar)
hook_chat_command("tripode", "Coloca tripode", cmd_tripode)
hook_chat_command("visor", "Activa/desactiva visor local", cmd_visor)
hook_chat_command("bloquear", "Bloquea quitar camara (host)", cmd_bloquear)
hook_chat_command("lakitu", "Cambia a Lakitu", cmd_lakitu)
hook_chat_command("caos", "Modo caos (host)", cmd_caos)
