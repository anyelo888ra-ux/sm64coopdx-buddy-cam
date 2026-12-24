-- name: Cámara Prestada DX
-- description: Un jugador controla la cámara mientras el otro juega. Se activa con 2+ jugadores. Incluye modo trípode (se cae y se agrieta), cambio a Lakitu, respawn con aviso y robo de cámara.

-- ================= CONFIGURACIÓN Y ESTADO GLOBAL =================
local gCamOwner = -1           -- índice global del jugador que lleva la cámara (-1 = nadie / Lakitu)
local gMode = "lakitu"         -- "player" | "tripod" | "lakitu"
local gTripodPos = { x = 0, y = 0, z = 0 }
local gTripodYaw = 0
local gTripodFallen = false    -- true si tumbaron el trípode
local gTripodCrackTimer = 0    -- frames que dura la grieta visible
local gActive = false          -- true cuando hay 2 o más jugadores
local gLastMsg = ""
local gMsgTimer = 0

-- Sincronización usando gGlobalSyncTable para que todos vean lo mismo
gGlobalSyncTable.camOwner = -1
gGlobalSyncTable.camMode = "lakitu"
gGlobalSyncTable.tripodX = 0
gGlobalSyncTable.tripodY = 0
gGlobalSyncTable.tripodZ = 0
gGlobalSyncTable.tripodFallen = false
gGlobalSyncTable.crackTimer = 0
gGlobalSyncTable.lastMsg = ""
gGlobalSyncTable.msgTimer = 0

-- ================= FUNCIONES DE UTILIDAD =================
local function show_global_msg(text, frames)
    gGlobalSyncTable.lastMsg = text
    gGlobalSyncTable.msgTimer = frames or 120 -- ~4 segundos a 30fps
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

-- ================= LÓGICA PRINCIPAL (CADA FRAME) =================
local function on_update()
    local players = count_active_players()
    gActive = (players >= 2)

    local mLocal = gMarioStates[0]
    local npLocal = gNetworkPlayers[0]

    -- Solo el servidor (host) gestiona las reglas automáticas y la asignación
    if network_is_server() then
        if not gActive then
            if gGlobalSyncTable.camOwner ~= -1 then
                gGlobalSyncTable.camOwner = -1
                gGlobalSyncTable.camMode = "lakitu"
                gGlobalSyncTable.tripodFallen = false
            end
        else
            -- Si no hay dueño asignado, darle la cámara al segundo jugador conectado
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

            -- Bajar temporizadores
            if gGlobalSyncTable.crackTimer > 0 then
                gGlobalSyncTable.crackTimer = gGlobalSyncTable.crackTimer - 1
            end
            if gGlobalSyncTable.msgTimer > 0 then
                gGlobalSyncTable.msgTimer = gGlobalSyncTable.msgTimer - 1
            end

            -- Verificar si el dueño sigue conectado
            local ownerM, ownerNP = get_player_by_global_index(gGlobalSyncTable.camOwner)
            if ownerM == nil then
                gGlobalSyncTable.camOwner = -1
                gGlobalSyncTable.camMode = "lakitu"
                show_global_msg("El camarografo se desconecto. Volviendo a Lakitu!", 120)
            else
                -- Respawn si la cámara/camarógrafo se cae al vacío
                if gGlobalSyncTable.camMode == "player" and ownerM.pos.y < ownerM.floorHeight - 800 then
                    gGlobalSyncTable.camMode = "lakitu"
                    show_global_msg("La camara se cayo al vacio! Reapareciendo con Lakitu...", 150)
                end

                -- Detectar si alguien tumba el trípode
                if gGlobalSyncTable.camMode == "tripod" and not gGlobalSyncTable.tripodFallen then
                    for i = 0, MAX_PLAYERS - 1 do
                        if gNetworkPlayers[i].connected then
                            local pm = gMarioStates[i]
                            local d = vec_dist(
                                pm.pos.x, pm.pos.y, pm.pos.z,
                                gGlobalSyncTable.tripodX, gGlobalSyncTable.tripodY, gGlobalSyncTable.tripodZ
                            )
                            -- Si alguien pasa muy cerca atacando o corriendo rápido
                            local isHitting = (pm.action & ACT_FLAG_ATTACKING) ~= 0 or pm.forwardVel > 20
                            if d < 120 and isHitting then
                                gGlobalSyncTable.tripodFallen = true
                                gGlobalSyncTable.crackTimer = 180 -- 6 segundos de grieta
                                show_global_msg(gNetworkPlayers[i].name .. " tumbo el tripode! Se rompio el lente!", 150)
                                break
                            end
                        end
                    end
                end
            end
        end
    end

    -- Leer valores sincronizados localmente
    gCamOwner = gGlobalSyncTable.camOwner
    gMode = gGlobalSyncTable.camMode
    gTripodPos.x = gGlobalSyncTable.tripodX
    gTripodPos.y = gGlobalSyncTable.tripodY
    gTripodPos.z = gGlobalSyncTable.tripodZ
    gTripodFallen = gGlobalSyncTable.tripodFallen
    gTripodCrackTimer = gGlobalSyncTable.crackTimer
    gLastMsg = gGlobalSyncTable.lastMsg
    gMsgTimer = gGlobalSyncTable.msgTimer
end

-- ================= CONTROL DE CÁMARA =================
local function on_mario_update(m)
    if m.playerIndex ~= 0 then return end
    if not gActive then return end

    local npLocal = gNetworkPlayers[0]
    local isOwner = (npLocal.globalIndex == gCamOwner)

    -- Botón L: el dueño planta o recoge el trípode
    if isOwner and (m.controller.buttonPressed & L_TRIG) ~= 0 then
        if gMode == "player" then
            gGlobalSyncTable.camMode = "tripod"
            gGlobalSyncTable.tripodX = m.pos.x
            gGlobalSyncTable.tripodY = m.pos.y + 120
            gGlobalSyncTable.tripodZ = m.pos.z
            gGlobalSyncTable.tripodFallen = false
            show_global_msg(npLocal.name .. " puso la camara en un tripode!", 120)
        elseif gMode == "tripod" then
            gGlobalSyncTable.camMode = "player"
            gGlobalSyncTable.tripodFallen = false
            show_global_msg(npLocal.name .. " recogio el tripode!", 90)
        end
    end

    -- Botón B: robar la cámara si estás cerca del dueño o del trípode
    if not isOwner and (m.controller.buttonPressed & B_BUTTON) ~= 0 then
        local ownerM = get_player_by_global_index(gCamOwner)
        local nearOwner = false
        if ownerM ~= nil then
            local d = vec_dist(m.pos.x, m.pos.y, m.pos.z, ownerM.pos.x, ownerM.pos.y, ownerM.pos.z)
            if d < 180 then nearOwner = true end
        end
        local nearTripod = false
        if gMode == "tripod" then
            local dt = vec_dist(m.pos.x, m.pos.y, m.pos.z, gTripodPos.x, gTripodPos.y, gTripodPos.z)
            if dt < 180 then nearTripod = true end
        end

        if nearOwner or nearTripod then
            gGlobalSyncTable.camOwner = npLocal.globalIndex
            gGlobalSyncTable.camMode = "player"
            gGlobalSyncTable.tripodFallen = false
            show_global_msg(npLocal.name .. " se robo la camara!", 120)
        end
    end

    -- Aplicar posición de cámara para los que NO son el dueño
    if not isOwner and gMode ~= "lakitu" then
        local ownerM, ownerNP = get_player_by_global_index(gCamOwner)

        -- Si están en otro nivel/área o muy lejos, volver a Lakitu
        if ownerM == nil or ownerNP.currLevelNum ~= npLocal.currLevelNum or ownerNP.currAreaIndex ~= npLocal.currAreaIndex then
            camera_unfreeze()
            return
        end

        local camX, camY, camZ
        if gMode == "player" then
            camX = ownerM.pos.x
            camY = ownerM.pos.y + 140
            camZ = ownerM.pos.z
        elseif gMode == "tripod" then
            camX = gTripodPos.x
            camY = gTripodPos.y
            camZ = gTripodPos.z
            -- Si el trípode se cayó, baja y se inclina mirando al suelo
            if gTripodFallen then
                camY = camY - 95
            end
        end

        local dist = vec_dist(m.pos.x, m.pos.y, m.pos.z, camX, camY, camZ)
        if dist > 2200 then
            -- Demasiado lejos: cambia a Lakitu
            camera_unfreeze()
        else
            camera_freeze()
            local focusX, focusY, focusZ = m.pos.x, m.pos.y + 80, m.pos.z
            if gMode == "tripod" and gTripodFallen then
                -- Mirar torcido al piso cuando lo tumban
                focusX = camX + 60
                focusY = camY - 40
                focusZ = camZ + 40
            end
            vec3f_set(gLakituState.pos, camX, camY, camZ)
            vec3f_set(gLakituState.focus, focusX, focusY, focusZ)
        end
    else
        camera_unfreeze()
    end
end

-- ================= HUD Y EFECTO DE GRIETA =================
local function draw_crack_effect(w, h)
    -- Dibuja líneas de grieta estilo lente roto en la pantalla
    djui_hud_set_color(255, 255, 255, 220)
    local cx = w * 0.5
    local cy = h * 0.5

    -- Grieta principal en diagonal
    for i = -8, 8 do
        djui_hud_render_rect(cx + i * 24, cy + i * 14, 18, 3)
        djui_hud_render_rect(cx - i * 18, cy + i * 20, 14, 2)
    end
    -- Ramas rotas alrededor del centro
    djui_hud_render_rect(cx - 120, cy - 10, 80, 2)
    djui_hud_render_rect(cx + 35, cy - 55, 65, 2)
    djui_hud_render_rect(cx - 60, cy + 50, 75, 2)
    djui_hud_render_rect(cx + 20, cy + 30, 90, 2)

    -- Tinte rojizo sutil por el golpe
    djui_hud_set_color(180, 20, 20, 45)
    djui_hud_render_rect(0, 0, w, h)
end

local function on_hud_render()
    djui_hud_set_resolution(RESOLUTION_DJUI)
    local w = djui_hud_get_screen_width()
    local h = djui_hud_get_screen_height()

    -- Si se rompió el trípode, mostrar grieta
    if gTripodCrackTimer > 0 then
        draw_crack_effect(w, h)
    end

    -- Etiqueta de estado arriba a la izquierda
    djui_hud_set_font(FONT_NORMAL)
    djui_hud_set_color(255, 255, 255, 255)

    local statusText = ""
    if not gActive then
        statusText = "Camara Prestada DX: Esperando 2do jugador..."
    else
        local _, ownerNP = get_player_by_global_index(gCamOwner)
        local ownerName = ownerNP and ownerNP.name or "Nadie"
        if gMode == "lakitu" then
            statusText = "Camara: LAKITU | Dueño: " .. ownerName
        elseif gMode == "player" then
            statusText = "Camara: " .. ownerName .. " (L: Tripode | B: Robar)"
        elseif gMode == "tripod" then
            if gTripodFallen then
                statusText = "Camara: TRIPODE CAIDO (L: Levantar)"
            else
                statusText = "Camara: TRIPODE (Cuidado no tumbarlo!)"
            end
        end
    end

    djui_hud_set_color(0, 0, 0, 140)
    djui_hud_render_rect(12, 12, djui_hud_measure_text(statusText) * 0.6 + 16, 28)
    djui_hud_set_color(255, 255, 255, 255)
    djui_hud_print_text(statusText, 20, 18, 0.6)

    -- Mensajes globales en el centro arriba
    if gMsgTimer > 0 and gLastMsg ~= "" then
        local scale = 0.75
        local tw = djui_hud_measure_text(gLastMsg) * scale
        djui_hud_set_color(0, 0, 0, 170)
        djui_hud_render_rect((w - tw) / 2 - 12, 56, tw + 24, 34)
        djui_hud_set_color(255, 220, 80, 255)
        djui_hud_print_text(gLastMsg, (w - tw) / 2, 64, scale)
    end
end

-- ================= COMANDOS DE CHAT =================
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

local function cmd_tripode()
    if not gActive then
        djui_chat_message_create("Necesitas 2 jugadores para usar el mod.")
        return true
    end
    local m = gMarioStates[0]
    local npLocal = gNetworkPlayers[0]
    if npLocal.globalIndex ~= gCamOwner then
        djui_chat_message_create("Solo el dueño de la camara puede poner el tripode. Usa /robar primero.")
        return true
    end
    gGlobalSyncTable.camMode = "tripod"
    gGlobalSyncTable.tripodX = m.pos.x
    gGlobalSyncTable.tripodY = m.pos.y + 120
    gGlobalSyncTable.tripodZ = m.pos.z
    gGlobalSyncTable.tripodFallen = false
    show_global_msg(npLocal.name .. " puso el tripode!", 120)
    return true
end

local function cmd_lakitu()
    gGlobalSyncTable.camMode = "lakitu"
    gGlobalSyncTable.tripodFallen = false
    show_global_msg("Camara cambiada a Lakitu!", 100)
    return true
end

-- ================= REGISTRO DE HOOKS =================
hook_event(HOOK_UPDATE, on_update)
hook_event(HOOK_MARIO_UPDATE, on_mario_update)
hook_event(HOOK_ON_HUD_RENDER, on_hud_render)

hook_chat_command("robar", "Roba la camara a otro jugador", cmd_robar)
hook_chat_command("tripode", "Coloca la camara como tripode", cmd_tripode)
hook_chat_command("lakitu", "Cambia la vista de nuevo a Lakitu", cmd_lakitu)
