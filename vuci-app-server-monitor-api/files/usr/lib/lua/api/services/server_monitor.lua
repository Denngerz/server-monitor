local ubus = require("ubus")
local FunctionService = require("api/FunctionService")

local ServerMonitor = FunctionService:new()

function ServerMonitor:GET_TYPE_servers()
	local conn = ubus.connect()
	if not conn then
		self:add_critical_error(100, "Failed to connect to ubus", "ubus")
		return
	end

	local servers_names = {}
	for _, obj in ipairs(conn:objects()) do
		local name = obj:match("^openvpn%.(.+)$")
		if name then
			local res = conn:call("openvpn." .. name, "clients", {})
			if res and res.success then
					servers_names[#servers_names + 1] = name
			end
		end
	end
	conn:close()

	return self:ResponseOK({ count = #servers_names, servers = servers_names })
end


function ServerMonitor:GET_TYPE_clients()
	local conn = ubus.connect()
	if not conn then
		self:add_critical_error(100, "Failed to connect to ubus", "ubus")
		return
	end

	local clients = {}
	for _, obj in ipairs(conn:objects()) do
		local name = obj:match("^openvpn%.(.+)$")
		if name then
			local res = conn:call("openvpn." .. name, "clients", {})
			if res and res.success then
				clients[name] = res.clients
			end
		end
	end
	conn:close()

	return self:ResponseOK({ clients = clients })
end

function ServerMonitor:Disconnect()
	local server = self.arguments.data.server
    local client = self.arguments.data.client
	local conn = ubus.connect()
	if not conn then
		self:add_critical_error(100, "Failed to connect to ubus", "ubus")
		return
	end

	local res = conn:call("openvpn." .. server, "disconnect", { client = client })
	conn:close();

	if not res then
		return self:add_critical_error(100, "Server not found: " .. server, "server")
	end
	if not res.success then
		return self:add_critical_error(100, res.error, "client")
	end

	return self:ResponseOK(res);
end

local disconnect = ServerMonitor:action("disconnect", ServerMonitor.Disconnect)

local srv = disconnect:option("server")
srv.require = true

local cl = disconnect:option("client")
cl.require = true

return ServerMonitor
