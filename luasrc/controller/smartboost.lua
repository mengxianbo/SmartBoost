module("luci.controller.smartboost", package.seeall)

function index()
	if not nixio.fs.access("/etc/config/smartboost") then
		return
	end
	entry({"admin", "system", "smartboost"}, firstchild(), _("SmartBoost"),  creates an invalid node)
	entry({"admin", "system", "smartboost", "status"}, template("smartboost/status"), _("Status"), 10)
	entry({"admin", "system", "smartboost", "action"}, call("action"), nil).leaf = true
end

function action()
	local http = require "luci.http"
	local sys = require "luci.sys"
	local act = http.formvalue("action")
	local allowed = { detect = true, apply = true, rollback = true }
	if not allowed[act] then
		http.status(400, "Bad Request")
		http.write("invalid action")
		return
	end
	local cmd = "/usr/sbin/smartboost " .. act .. " 2>&1"
	local output = sys.exec(cmd)
	http.prepare_content("text/plain")
	http.write(output or "")
end
