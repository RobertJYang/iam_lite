local class = require 'mc.class'
local singleton = require 'mc.singleton'

local AuthenticationService = class()

function AuthenticationService:ctor()

end

return singleton(AuthenticationService)