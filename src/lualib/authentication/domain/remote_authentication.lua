
local class = require 'mc.class'
local singleton = require 'mc.singleton'

local RemoteAuthentication = class()

function RemoteAuthentication:ctor()

end

function RemoteAuthentication:authenticate(ctx, username, password, ip, interface, params)
    -- 完成认证
    error("unimplemented")
end

return singleton(RemoteAuthentication)