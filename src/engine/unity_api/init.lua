-- EVOL Engine Unity-like Scripting API (Fachada Principal - Fase 1)
-- Uso:
--   local Evol = require("src.engine.unity_api")
--   local Vector2, Mathf, Time, MonoBehaviour, GameObject =
--     Evol.Vector2, Evol.Mathf, Evol.Time, Evol.MonoBehaviour, Evol.GameObject

local Mathf = require("src.engine.unity_api.mathf")
local Vector2 = require("src.engine.unity_api.vector2")
local Time = require("src.engine.unity_api.time")
local Color = require("src.engine.unity_api.color")
local Random = require("src.engine.unity_api.random")
local Transform = require("src.engine.unity_api.transform")
local Coroutines = require("src.engine.unity_api.coroutines")
local MonoBehaviour = require("src.engine.unity_api.mono_behaviour")
local GOMod = require("src.engine.unity_api.game_object")
local Bridges = require("src.engine.unity_api.bridges")
local HotReload = require("src.engine.unity_api.hot_reload")
local LayerMask = require("src.engine.unity_api.layer_mask")

return {
  Mathf = Mathf,
  Vector2 = Vector2,
  Time = Time,
  Color = Color,
  Random = Random,
  Transform = Transform,
  MonoBehaviour = MonoBehaviour,
  GameObject = GOMod.GameObject,
  World = GOMod.World,
  HotReload = HotReload,
  LayerMask = LayerMask,
  CoroutineRunner = Coroutines.Runner,
  WaitForSeconds = Coroutines.WaitForSeconds,
  WaitForSecondsRealtime = Coroutines.WaitForSecondsRealtime,
  WaitUntil = Coroutines.WaitUntil,
  WaitWhile = Coroutines.WaitWhile,
  Input = Bridges.Input,
  Physics2D = Bridges.Physics2D,
  Debug = Bridges.Debug,
}
