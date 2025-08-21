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
local mc_utils = require 'mc.utils'
local test_common = require 'test_common.utils'
local iam_enum = require 'class.types.types'
local mc_context = require 'mc.context'
local file_utils = require 'utils.file'
local iam_core = require 'iam_core'
local bus

-- 添加libiam依赖路径
package.path = '../../temp/opt/bmc/lualib/libiam/?.lua;' .. package.path

local function copy_file_real_path(file_from, file_to)
    local real_path_from = iam_core.format_realpath(file_from)
    local real_path_to = iam_core.format_realpath(file_to)
    local ret = file_utils.copy_file_s(real_path_from, real_path_to)
    assert(ret == 0)
end

local function prepare_key_mgmt_data(test_data_dir)
    local absolute_test_data_dir = os.getenv('PROJECT_DIR') .. '/' .. test_data_dir
    skynet.setenv('KSF_PATH', absolute_test_data_dir)
    skynet.setenv('KSF_BAK_PATH', absolute_test_data_dir)
    skynet.setenv('KSF_DEFAULT_PATH', absolute_test_data_dir)
end

-- 持久化文件打桩
local function prepare_persistence_data(test_data_dir)
    local src = os.getenv('ROOT_DIR') .. '/test_data/apps/persistence/mmcblk0p8'
    local dst = test_data_dir .. '/mmcblk0p8'
    copy_file_real_path(src, dst)
end


local function prepare_test_data()
    local test_data_dir = skynet.getenv('TEST_DATA_DIR')
    os.execute('mkdir -p ' .. test_data_dir)
    os.execute('mkdir -p ' .. '/tmp/test_dump')

    prepare_key_mgmt_data(test_data_dir)

    mc_utils.mkdir(test_data_dir, mc_utils.S_IRWXU)
    mc_utils.mkdir(test_data_dir .. 'tmp', mc_utils.S_IRWXU)
    mc_utils.mkdir(test_data_dir .. 'home', mc_utils.S_IRWXU)
    mc_utils.mkdir(test_data_dir .. 'dev', mc_utils.S_IRWXU)
    mc_utils.mkdir(test_data_dir .. 'dev/shm', mc_utils.S_IRWXU)
    mc_utils.mkdir(test_data_dir .. 'dev/shm/tmp', mc_utils.S_IRWXU)
    copy_file_real_path('test/unit/test_data/passwd', test_data_dir .. '/passwd')
    copy_file_real_path('test/unit/test_data/shadow', test_data_dir .. '/shadow')
    copy_file_real_path('test/unit/test_data/group', test_data_dir .. '/group')
    copy_file_real_path('test/unit/test_data/ipmi', test_data_dir .. '/ipmi')
    copy_file_real_path('test/unit/test_data/datatocheck_default.dat',
        test_data_dir .. '/datatocheck_default.dat')
    copy_file_real_path('test/unit/test_data/weakdictionary', test_data_dir .. '/weakdictionary')
    copy_file_real_path('test/unit/test_data/dsa_openssh_key.pub', test_data_dir .. '/tmp/dsa_openssh_key.pub')
    copy_file_real_path('test/unit/test_data/openssh_key.pub', test_data_dir .. '/tmp/openssh_key.pub')
    copy_file_real_path('test/unit/test_data/ssh2_key.pub', test_data_dir .. '/tmp/ssh2_key.pub')
    copy_file_real_path('test/unit/test_data/pem_key.pub', test_data_dir .. '/tmp/pem_key.pub')
    local tallylog_dir = skynet.getenv('PAM_TALLY_LOG_DIR')
    mc_utils.mkdir('mkdir -p ' .. tallylog_dir, mc_utils.S_IRWXU)
    copy_file_real_path('test/unit/test_data/pem_key.pub', test_data_dir .. '/tmp/pem_key.pub')
    copy_file_real_path('test/unit/test_data/pam_faillock', test_data_dir .. '/pam_faillock')

    copy_file_real_path('test/unit/test_data/10d0c073.0', test_data_dir .. '/10d0c073.0')
    -- 复制双因素证书文件
    copy_file_real_path('test/unit/test_data/ca.crt', test_data_dir .. '/ca.crt')
    copy_file_real_path('test/unit/test_data/client.crt', test_data_dir .. '/client.crt')
    copy_file_real_path('test/unit/test_data/ca.crl', test_data_dir .. '/ca.crl')
    copy_file_real_path('test/integration/mock/infrastructure/file_proxy.lua',
        'temp/opt/bmc/apps/account/lualib/infrastructure/file_proxy.lua')
    -- soctrl打桩
    assert(os.execute('mkdir -p ' .. test_data_dir .. '/usr/lib64') == true)
    assert(mc_utils.copy_file('temp/usr/lib64/mock/libsoc_adapter_it.so',
        test_data_dir .. '/usr/lib64/libsoc_adapter.so') == true)
    -- 由于集成测试是单进程，必须去掉kmc重复初始化流程，业务才能正常使用kmc服务
    os.execute("sed -i '/kmc.initialize/,+4d' temp/opt/bmc/lualib/key_mgmt/key_client_lib.lua")
end

local function clear_test_data(exit_test)
    log:info('clear test data')
    local test_data_dir = skynet.getenv('TEST_DATA_DIR')
    if not exit_test then
        return mc_utils.remove_file(test_data_dir)
    end

    skynet.timeout(0, function()
        skynet.sleep(20)
        skynet.abort()
        mc_utils.remove_file(test_data_dir)
        mc_utils.remove_file('/tmp/test_dump')
    end)
end

local function test_iam()
    log:info('================ test start ================')
    skynet.sleep(1000)
    local _, token, _, session_id = pcall(bus.call, bus, 'bmc.kepler.iam',
        '/bmc/kepler/SessionService/Sessions',
        'bmc.kepler.SessionService.Sessions', 'NewSession', 'a{ss}sayyssa{ss}', mc_context.new('WEB', 'NA', 'NA'),
        'Administrator','openUBMC@2025', iam_enum.SessionType.GUI:value(), 'LocaliBMC', '127.0.0.1', {})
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
    skynet.uniqueservice('key_mgmt/service/main')
    skynet.uniqueservice('maca/service/main')
    skynet.uniqueservice('hwdiscovery/service/main')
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
