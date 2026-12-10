module("luci.controller.smartboost", package.seeall)

function index()
	if not nixio.fs.access("/etc/config/smartboost") then
		return
	end

	entry({"admin", "system", "smartboost"}, firstchild(), _("SmartBoost"), 90)
	entry({"admin", "system", "smartboost", "status"}, template("smartboost/status"), _("运行状态"), 10)
	entry({"admin", "system", "smartboost", "action"}, call("action")).leaf = true
end

function action()
	local http = require "luci.http"
	local sys = require "luci.sys"
	local dispatcher = require "luci.dispatcher"
	local act = http.formvalue("action")
	local allowed = { detect = true, apply = true, rollback = true }

	-- LuCI's dispatcher validates both POST and the session CSRF token.
	if not dispatcher.test_post_security() then
		return
	end

	if not allowed[act] then
		http.status(400, "Bad Request")
		http.prepare_content("text/plain; charset=utf-8")
		http.write("无效的操作请求")
		return
	end

	local output = sys.exec("/usr/sbin/smartboost " .. act .. " 2>&1")
	http.prepare_content("text/plain; charset=utf-8")
	http.write(output or "操作已执行，但没有返回信息。")
end
