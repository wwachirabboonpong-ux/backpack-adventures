--!strict
-- Server Simulation Queue: max 4 battles per Heartbeat within an 8ms CPU budget.

local RunService = game:GetService("RunService")

local MAX_JOBS_PER_FRAME = 4
local MAX_BUDGET_SEC = 0.008

local SimulationQueue = {}

local queue: { () -> () } = {}
local head = 1
local connection: RBXScriptConnection? = nil

local function step()
	if head > #queue then
		return
	end

	local startTime = os.clock()
	local processed = 0

	while head <= #queue and processed < MAX_JOBS_PER_FRAME do
		local job = queue[head]
		queue[head] = nil :: any
		head += 1
		processed += 1

		local ok, err = pcall(job)
		if not ok then
			warn("[SimulationQueue] Job error: " .. tostring(err))
		end

		if (os.clock() - startTime) >= MAX_BUDGET_SEC then
			break
		end
	end

	if head > #queue then
		table.clear(queue)
		head = 1
	end
end

function SimulationQueue.Start()
	if connection ~= nil then
		return
	end
	connection = RunService.Heartbeat:Connect(step)
end

function SimulationQueue.Enqueue(jobFn: () -> ())
	SimulationQueue.Start()
	table.insert(queue, jobFn)
end

function SimulationQueue.Stop()
	if connection ~= nil then
		connection:Disconnect()
		connection = nil
	end
	table.clear(queue)
	head = 1
end

return SimulationQueue
