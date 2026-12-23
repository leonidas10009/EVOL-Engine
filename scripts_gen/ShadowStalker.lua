-- Auto-generado por EVOL cs2lua desde E:/ProyectoProgramacion/Proyectos/motor juego 2d/scripts_cs/ShadowStalker.cs
local Evol = require("src.engine.unity_api")
local MonoBehaviour = Evol.MonoBehaviour
local Vector2 = Evol.Vector2
local Mathf = Evol.Mathf
local Time = Evol.Time
local Color = Evol.Color
local Random = Evol.Random
local GameObject = Evol.GameObject
local Input = Evol.Input
local Physics2D = Evol.Physics2D
local Debug = Evol.Debug
local WaitForSeconds = Evol.WaitForSeconds
local WaitForSecondsRealtime = Evol.WaitForSecondsRealtime
local WaitUntil = Evol.WaitUntil
local WaitWhile = Evol.WaitWhile

local ShadowStalker = MonoBehaviour.define("ShadowStalker", {
  moveSpeed = 120,
  aggroRadius = 260,
  waypoints = { Vector2.new(0, 0), Vector2.new(100, 0) },
  currentWaypoint = 0,
  player = nil,
  isStunned = false,
  isChasing = false,
})

function ShadowStalker:Start()
  local playerObj = GameObject.FindWithTag("Player")
  if (playerObj ~= nil) then
    self.player = playerObj.transform
  end
end

function ShadowStalker:Update()
  if (self.isStunned or (self.player == nil)) then
    return
  end
  local dist = Vector2.Distance(self.transform.position, self.player.position)
  self.isChasing = (dist <= self.aggroRadius)
  local target = ((self.isChasing) and (self.player.position) or (self.waypoints[(self.currentWaypoint) + 1]))
  self.transform.position = Vector2.MoveTowards(self.transform.position, target, (self.moveSpeed * Time.deltaTime))
  if ((not self.isChasing) and (Vector2.Distance(self.transform.position, target) < 8)) then
    self.currentWaypoint = (((self.currentWaypoint + 1)) % #self.waypoints)
  end
end

function ShadowStalker:OnTriggerEnter2D(zone)
  if (zone.tag == "LanternBurst") then
    self:StartCoroutine(function() self:StunRoutine(0.1) end)
  end
end

function ShadowStalker:StunRoutine(duration)
  self.isStunned = true
  coroutine.yield(WaitForSeconds(duration))
  self.isStunned = false
end


return ShadowStalker
