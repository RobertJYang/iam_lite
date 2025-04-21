-- Copyright (c) 2024 Huawei Technologies Co., Ltd.
-- openUBMC is licensed under Mulan PSL v2.
-- You can use this software according to the terms and conditions of the Mulan PSL v2.
-- You may obtain a copy of Mulan PSL v2 at:
--          http://license.coscl.org.cn/MulanPSL2
-- THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
-- EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
-- MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
-- See the Mulan PSL v2 for more details.

local skynet = require 'skynet'
require 'skynet.manager'
local log = require 'mc.logging'
local utils = require 'mc.utils'
local test_common = require 'test_common.utils'
local iam_enum = require 'class.types.types'
local mc_context = require 'mc.context'
local bus

local function prepare_test_data()
    local test_data_dir = skynet.getenv('TEST_DATA_DIR')
    os.execute('mkdir -p ' .. test_data_dir)
    os.execute('mkdir -p ' .. '/tmp/test_dump')
end

local function clear_test_data(exit_test)
    log:info('clear test data')
    local test_data_dir = skynet.getenv('TEST_DATA_DIR')
    if not exit_test then
        return utils.remove_file(test_data_dir)
    end

    skynet.timeout(0, function()
        skynet.sleep(20)
        skynet.abort()
        utils.remove_file(test_data_dir)
        utils.remove_file('/tmp/test_dump')
    end)
end

local function test_iam()
    log:info('================ test start ================')
    local _, token, _, session_id = pcall(bus.call, bus, 'bmc.kepler.iam',
        '/bmc/kepler/SessionService/Sessions',
        'bmc.kepler.SessionService.Sessions', 'NewSession', 'a{ss}sayyssa{ss}', mc_context.new(),
        'Administrator','Admin@9000', iam_enum.SessionType.GUI:value(), 'LocaliBMC', '127.0.0.1', {})
    log:notice(token)
    log:notice(session_id)
    skynet.sleep(2000)
    log:info('================ test complete ================')
end

skynet.start(function()
    clear_test_data(false)
    prepare_test_data()
    bus = test_common.dbus_launch()
    skynet.uniqueservice('persistence/service/main')
    skynet.uniqueservice('account/service/main')
    skynet.uniqueservice('main')
    skynet.fork(function()
        local ok, err = pcall(test_iam)
        clear_test_data(true)
        if not ok then
            error(err)
        end
    end)
end)
