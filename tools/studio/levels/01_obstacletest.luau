-- Testparcours für die Hindernisse (Studio-Test: Places.StudioTestLevel = "ObstacleTest").

return function(Kit)
	local V = Vector3.new
	local b = Kit.new("ObstacleTest", { VoidHeight = -40 })
	b:islet("L", V(0, 0, 0))
	b:start(V(0, 0, 10), 0)
	b:spinBloom(V(0, -1, -27), 35)
	b:islet("M", V(0, 0, -52))
	b:sweeper(V(0, 0, -52), 70, 0)
	b:thorns(V(8, 0, -8), 0)
	b:blinkLeaf(V(0, 0, -74), 3, 0, 0.6, 90)
	b:islet("M", V(0, 0, -98))
	b:updraft(V(6, 0, -98), 34, 30)
	b:islet("S", V(30, 30, -110))
	b:conveyor(V(0, 0.6, -112), V(0, 0.6, -150), 7, 20)
	b:islet("M", V(0, 0, -164))
	b:swing(V(0, 0, -190), 18, 35, 4, 0, 0)
	b:islet("M", V(0, 0, -214))
	b:goal(V(0, 0, -218), 0)
	return b:finish()
end
