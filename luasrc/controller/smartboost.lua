module("luci.controller.smartboost", package.seeall)

function index()
	if not nixio.fs.access("/etc/config/smartboost") then
		return
	end

	entry({"admin", "system", "smartboost"}, firstchild(), _("SmartBoost"), 90)
	entry({"admin", "system", "smartboost", "status"}, template("smartboost/status"), _("Status"), 10)
	entry({"admin", "system", "smartboost", "action"}, call("action")).leaf = true
end

function action()
	local http = require "luci.http"
	local sys = require "luci.sys"
	local act = http.formvalue("action")
	local allowed = { detect = true, apply = true, rollback = true }

	if http.getenv("REQUEST_METHOD") ~= "POST" or not allowed[act] then
		http.status(400, "Bad Request")
		http.write("invalid request")
		return
	end

	local output = sys.exec("/usr/sbin/smartboost " .. act .. " 2>&1")
	http.prepare_content("text/plain")
	http.write(output or "")
end
