-- Copyright (c) 2024 Huawei Technologies Co., Ltd.
-- openUBMC is licensed under Mulan PSL v2.
-- You can use this software according to the terms and conditions of the Mulan PSL v2.
-- You may obtain a copy of Mulan PSL v2 at:
--          http://license.coscl.org.cn/MulanPSL2
-- THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
-- EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
-- MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
-- See the Mulan PSL v2 for more details.

-- 添加libiam依赖路径
package.path = '/opt/bmc/lualib/libiam/?.lua;' .. package.path
require 'skynet.manager'
local skynet = require 'skynet'
local logging = require 'mc.logging'
local iam_app = require 'iam_app'

local CMD = {}

function CMD.exit()
    logging:notice('iam service exit')
end

skynet.start(function()
    skynet.uniqueservice('sd_bus')
    skynet.register('iam')
    local ok, err = pcall(iam_app.new)
    if not ok then
        logging:error('iam start failed, err: %s', err)
    end
    skynet.dispatch('lua', function(_, _, cmd, ...)
        local f = assert(CMD[cmd])
        skynet.ret(skynet.pack(f(...)))
    end)
end)