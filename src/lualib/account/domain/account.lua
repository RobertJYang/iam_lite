local class = require 'mc.class'
local singleton = require 'mc.singleton'


-- 账户信息，从资源树同步到本地

local Account = class()

function Account:ctor()

end

return singleton(Account)