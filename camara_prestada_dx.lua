-- name: Cámara Prestada DX
-- description: v0.4.0 - HUD completo sin desbordes, visor activo para todos al iniciar, bloqueo de camara, respawn al caer del mapa, tripode con grieta y modo caos.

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

-- Ajustes locales (visor activo desde el inicio para todos, sin depender de R)
local gViewerEnabled = true
local gCamDistance = 420
local gCamHeight = 170
local gShakeTimer = 0
local gChaosTimer = 0
local gLastMsgTick = 0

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
local function safe_text(str, maxLen)
    if type(str) ~= "string" then return "" end
    return string.sub(str, 1, maxLen or 44)
end

local function show_global_msg(text, frames)
    gGlobalSyncTable.lastMsg = safe_text(text, 52)
    gGlobalSyncTable.msgTimer = frames or 120
end

local function notify_local_once(text)
    if gLastMsgTick <= 0 then
        djui_chat_message_create(safe_text(text, 64))
        gLastMsgTick = 20
    end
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

    if gShakeTimer > 0 then gShakeTimer = gShakeTimer - 1 end
    if gLastMsgTick > 0 then gLastMsgTick = gLastMsgTick - 1 end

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
                        show_global_msg(safe_text(gNetworkPlayers[i].name, 16) .. " lleva la camara", 120)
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

            -- Modo Caos (rota dueño y ángulo cada ~7s)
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
                        show_global_msg("CAOS! Camara: " .. safe_text(pick.name, 14), 120)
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
                -- Respawn al caer fuera del mapa / vacío
                if ownerM.pos.y < -3000 then
                    mario_set_forward_vel(ownerM, 0)
                    vec3f_set(ownerM.pos, 0, 1200, 0)
                    gGlobalSyncTable.camMode = "player"
                    gGlobalSyncTable.tripodFallen = false
                    show_global_msg("Respawn por caida del mapa!", 140)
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
                            if d < 145 and (pm.forwardVel > 24 or pm.hurtCounter > 0) then
                                gGlobalSyncTable.tripodFallen = true
                                gGlobalSyncTable.crackTimer = 180
                                local who = (pm.playerIndex == 0) and npLocal.name or gNetworkPlayers[i].name
                                show_global_msg(safe_text(who, 14) .. " tumbo el tripode!", 150)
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

    if m.hurtCounter > 0 or (m.peakHeight - m.pos.y > 900 and m.vel.y < -50) then
        trigger_shake(14)
    end

    -- Zoom con D-Pad Arriba / Abajo
    if (m.controller.buttonPressed & U_JPAD) ~= 0 then
        gCamDistance = math.max(180, gCamDistance - 80)
        notify_local_once("Zoom: " .. gCamDistance)
    elseif (m.controller.buttonPressed & D_JPAD) ~= 0 then
        gCamDistance = math.min(900, gCamDistance + 80)
        notify_local_once("Zoom: " .. gCamDistance)
    end

    -- R: alternar visor local (ya viene activo para todos al iniciar)
    if (m.controller.buttonPressed & R_TRIG) ~= 0 then
        gViewerEnabled = not gViewerEnabled
        notify_local_once(gViewerEnabled and "Visor: ON" or "Visor: OFF")
    end

    -- L: plantar, levantar trípode caído o recoger
    if isOwner and (m.controller.buttonPressed & L_TRIG) ~= 0 then
        if gMode == "player" then
            gGlobalSyncTable.camMode = "tripod"
            gGlobalSyncTable.tripodX = m.pos.x
            gGlobalSyncTable.tripodY = m.pos.y + 120
            gGlobalSyncTable.tripodZ = m.pos.z
            gGlobalSyncTable.tripodYaw = m.faceAngle.y
            gGlobalSyncTable.tripodFallen = false
            show_global_msg(safe_text(npLocal.name, 14) .. " puso el tripode", 120)
        elseif gMode == "tripod" and gTripodFallen then
            gGlobalSyncTable.tripodFallen = false
            gGlobalSyncTable.crackTimer = 0
            show_global_msg("Tripode levantado y reparado", 100)
        elseif gMode == "tripod" then
            gGlobalSyncTable.camMode = "player"
            gGlobalSyncTable.tripodFallen = false
            show_global_msg(safe_text(npLocal.name, 14) .. " recogio el tripode", 90)
        end
    end

    -- B: robar cámara cerca del dueño o del trípode
    if not isOwner and (m.controller.buttonPressed & B_BUTTON) ~= 0 then
        local ownerM = get_player_by_global_index(gCamOwner)
        local nearOwner = ownerM ~= nil and vec_dist(m.pos.x, m.pos.y, m.pos.z, ownerM.pos.x, ownerM.pos.y, ownerM.pos.z) < 190
        local nearTripod = (gMode == "tripod") and vec_dist(m.pos.x, m.pos.y, m.pos.z, gTripodPos.x, gTripodPos.y, gTripodPos.z) < 190

        if nearOwner or nearTripod then
            gGlobalSyncTable.camOwner = npLocal.globalIndex
            gGlobalSyncTable.camMode = "player"
            gGlobalSyncTable.tripodFallen = false
            trigger_shake(18)
            show_global_msg(safe_text(npLocal.name, 14) .. " robo la camara!", 120)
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

-- ================= HUD COMPLETO SIN DESBORDES =================
local function draw_crack_effect(w, h)
    djui_hud_set_color(255, 255, 255, 215)
    local cx = w * 0.5
    local cy = h * 0.5

    for i = -7, 7 do
        djui_hud_render_rect(cx + i * 22, cy + i * 13, 16, 2)
        djui_hud_render_rect(cx - i * 16, cy + i * 18, 12, 2)
    end
    djui_hud_render_rect(cx - 110, cy - 10, 72, 2)
    djui_hud_render_rect(cx + 32, cy - 50, 58, 2)
    djui_hud_render_rect(cx - 56, cy + 46, 68, 2)

    djui_hud_set_color(180, 20, 20, 40)
    djui_hud_render_rect(0, 0, w, h)
end

local function draw_monitor_frame(w, h, isOwner)
    djui_hud_set_color(220, 30, 30, 210)
    djui_hud_render_rect(w - 118, 44, 9, 9)
    djui_hud_set_font(FONT_NORMAL)
    djui_hud_set_color(255, 255, 255, 230)
    djui_hud_print_text(isOwner and "REC" or "LIVE", w - 103, 42, 0.45)

    djui_hud_set_color(255, 255, 255, 45)
    djui_hud_render_rect(20, 68, w - 40, 2)
    djui_hud_render_rect(20, h - 28, w - 40, 2)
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

    if gActive and gViewerEnabled and gMode ~= "lakitu" then
        draw_monitor_frame(w, h, isOwner)
    end

    djui_hud_set_font(FONT_NORMAL)

    local statusText = ""
    if not gActive then
        statusText = "Esperando 2do jugador..."
    else
        local _, ownerNP = get_player_by_global_index(gCamOwner)
        local ownerName = safe_text(ownerNP and ownerNP.name or "Nadie", 12)
        local chaosTag = gGlobalSyncTable.chaosEnabled and " [CAOS]" or ""
        local lockTag = gGlobalSyncTable.lockCam and " [LOCK]" or ""
        if gMode == "lakitu" then
            statusText = "LAKITU | " .. ownerName .. chaosTag .. lockTag
        elseif gMode == "player" then
            statusText = ownerName .. " (L:Trip B:Rob R:Vis)" .. chaosTag .. lockTag
        elseif gMode == "tripod" then
            statusText = (gTripodFallen and "TRIPODE CAIDO (L:Reparar)" or "TRIPODE (L:Recoger)") .. chaosTag
        end
    end

    local scale = 0.42
    local maxBoxW = math.min(w * 0.56, 360)
    local textW = math.min(djui_hud_measure_text(statusText) * scale, maxBoxW - 12)
    djui_hud_set_color(0, 0, 0, 145)
    djui_hud_render_rect(12, 40, textW + 12, 18)
    djui_hud_set_color(255, 255, 255, 255)
    djui_hud_print_text(safe_text(statusText, 44), 18, 44, scale)

    if gMsgTimer > 0 and gLastMsg ~= "" then
        local mScale = 0.45
        local mBoxW = math.min(w * 0.52, 320)
        local mBoxX = (w - mBoxW) * 0.5
        djui_hud_set_color(0, 0, 0, 165)
        djui_hud_render_rect(mBoxX, 82, mBoxW, 20)
        djui_hud_set_color(255, 225, 90, 255)
        djui_hud_print_text(safe_text(gLastMsg, 46), mBoxX + 8, 86, mScale)
    end
end

-- ================= COMANDOS =================
local function cmd_robar()
    if not gActive then return true end
    local npLocal = gNetworkPlayers[0]
    gGlobalSyncTable.camOwner = npLocal.globalIndex
    gGlobalSyncTable.camMode = "player"
    gGlobalSyncTable.tripodFallen = false
    show_global_msg(safe_text(npLocal.name, 14) .. " robo la camara!", 120)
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
            show_global_msg("Camara pasada a " .. safe_text(gNetworkPlayers[i].name, 14), 120)
            return true
        end
    end
    return true
end

local function cmd_visor()
    gViewerEnabled = not gViewerEnabled
    notify_local_once(gViewerEnabled and "Visor: ON" or "Visor: OFF")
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
    show_global_msg("Tripode colocado", 110)
    return true
end

local function cmd_reparar()
    if gMode ~= "tripod" then return true end
    gGlobalSyncTable.tripodFallen = false
    gGlobalSyncTable.crackTimer = 0
    show_global_msg("Tripode reparado", 100)
    return true
end

local function cmd_altura(msg)
    local val = tonumber(msg)
    if val then
        gCamHeight = math.max(60, math.min(500, val))
        notify_local_once("Altura de camara: " .. gCamHeight)
    end
    return true
end

local function cmd_bloquear()
    if not network_is_server() then return true end
    gGlobalSyncTable.lockCam = not gGlobalSyncTable.lockCam
    show_global_msg(gGlobalSyncTable.lockCam and "Camara bloqueada" or "Camara desbloqueada", 110)
    return true
end

local function cmd_lakitu()
    if gGlobalSyncTable.lockCam and not network_is_server() then
        notify_local_once("Camara bloqueada por el host")
        return true
    end
    gGlobalSyncTable.camMode = "lakitu"
    gGlobalSyncTable.tripodFallen = false
    show_global_msg("Camara en Lakitu", 100)
    return true
end

local function cmd_caos()
    if not network_is_server() then return true end
    gGlobalSyncTable.chaosEnabled = not gGlobalSyncTable.chaosEnabled
    show_global_msg(gGlobalSyncTable.chaosEnabled and "CAOS ON" or "CAOS OFF", 120)
    return true
end

-- ================= HOOKS =================
hook_event(HOOK_UPDATE, on_update)
hook_event(HOOK_MARIO_UPDATE, on_mario_update)
hook_event(HOOK_ON_HUD_RENDER, on_hud_render)

hook_chat_command("robar", "Roba la camara", cmd_robar)
hook_chat_command("pasar", "Pasa la camara", cmd_pasar)
hook_chat_command("visor", "Activa/desactiva visor local", cmd_visor)
hook_chat_command("tripode", "Coloca tripode", cmd_tripode)
hook_chat_command("reparar", "Repara y levanta el tripode", cmd_reparar)
hook_chat_command("altura", "Ajusta altura de camara (60-500)", cmd_altura)
hook_chat_command("bloquear", "Bloquea quitar camara (host)", cmd_bloquear)
hook_chat_command("lakitu", "Cambia a Lakitu", cmd_lakitu)
hook_chat_command("caos", "Modo caos (host)", cmd_caos)
