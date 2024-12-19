
local class = require 'mc.class'
local singleton = require 'mc.singleton'

local LocalAuthentication = class()

function LocalAuthentication:ctor()

end

function LocalAuthentication:authenticate(ctx, username, password, ip, interface, params)
    -- 完成认证

end

return singleton(LocalAuthentication)