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
local mc_admin = require 'mc.mc_admin'
local Class = require 'mc.class'

local IamService = require 'iam.service'
local IamEnum = require 'class.types.types'
local SessionService = require 'service.session_service'
local Authentication = require 'service.authentication'
local KmcClient = require 'infrastructure.kmc_client'
local ipmi_cmds = require 'iam.ipmi.ipmi'
local client = require 'iam.client'
local user_config = require 'user_config'
local iam_core = require 'iam_core'
local utils_core = require 'utils.core'
local log = require 'mc.logging'
local AccountLock = require 'domain.account_lock'
local ldap_config = require 'domain.ldap_config'
local ldap_controller_collection = require 'domain.ldap.ldap_controller_collection'
local kerberos_config = require 'domain.kerberos_config'
local remote_group_service = require 'service.remote_group_service'
local remote_group_collection = require 'domain.remote_group.remote_group_collection'
local remote_groups_config = require 'domain.remote_groups_config'
local certificate_authentication = require 'domain.certificate_authentication'
local access_service = require 'service.access_service'
local ldap_authentication = require 'service.ldap_authentication'
local object_manage = require 'mc.mdb.object_manage'
local iam_utils = require 'infrastructure.iam_utils'
local reboot = require 'mc.mdb.micro_component.reboot'
local iam_type_sessions = require 'iam.json_types.Sessions'
local operation_logger = require 'interface.operation_logger'
local ipmi_running_record = require 'infrastructure.ipmi_running_record'
local session_ipmi = require 'interface.ipmi.session_ipmi'
local account_service_ipmi = require 'interface.ipmi.account_service_ipmi'
local authentication_ipmi = require 'interface.ipmi.authentication_ipmi'
local certificate_authentication_ipmi = require 'interface.ipmi.certificate_authentication_ipmi'
local ldap_service_ipmi = require 'interface.ipmi.ldap_service_ipmi'
local remote_group_ipmi = require 'interface.ipmi.remote_group_ipmi'
local db_upgrade = require 'infrastructure.db_upgrade'
local intf_debug = require 'mc.mdb.micro_component.debug'
local dump = require 'interface.dump'
local config_handle = require 'interface.config_mgmt.config_handle'
local authentication_mdb = require 'interface.mdb.authentication_mdb'
local certificate_authentication_mdb = require 'interface.mdb.certificate_authentication_mdb'
local kerberos_config_mdb = require 'interface.mdb.kerberos_config_mdb'
local ldap_config_mdb = require 'interface.mdb.ldap_config_mdb'
local ldap_controller_mdb = require 'interface.mdb.ldap_controller_mdb'
local remote_group_mdb = require 'interface.mdb.remote_group_mdb'
local remote_groups_mdb = require 'interface.mdb.remote_groups_mdb'
local session_mdb = require 'interface.mdb.session_mdb'
local sessions_mdb = require 'interface.mdb.sessions_mdb'
local session_service_mdb = require 'interface.mdb.session_service_mdb'
local mdb_service = require 'mc.mdb.mdb_service'
local orm_object_manage = require 'mc.orm.object_manage'
local account_cache = require 'domain.cache.account_cache'
local authentication_config = require 'domain.authentication_config'
local account_cache_mdb = require 'interface.mdb.account_cache_mdb'
local account_service_cache = require 'domain.cache.account_service_cache'
local account_service_cache_mdb = require 'interface.mdb.account_service_cache_mdb'
local account_policy_cache = require 'interface.mdb.account_policy_cache_mdb'
local role_cache = require 'domain.cache.role_cache'
local role_cache_mdb = require 'interface.mdb.role_cache_mdb'
local login_rule_cache = require 'domain.cache.login_rule_cache'
local login_rule_cache_mdb = require 'interface.mdb.login_rule_cache_mdb'
local ldap_config_ipmi = require 'interface.ipmi.ldap_config_ipmi'
local reset = require 'mc.mdb.micro_component.reset'
local inter_chassis_validator = require 'domain.inter_chassis_whitelist.inter_chassis_validator'

local IamApp = Class(IamService)

local function update_config()
    -- 路径类地址转换为绝对路径
    local path_key = {
        ['PAM_TALLY_LOG_DIR'] = true,
        ['PAM_FAILLOCK'] = true,
        ['TEMP_PAM_FAILLOCK'] = true,
        ['PAM_FAILLOCK_PRE'] = true,
        ['TEMP_PAM_FAILLOCK_PRE'] = true,
        ['TMP_PATH'] = true,
        ['SSH_PUBLIC_KEY_PARSE_PATH'] = true,
        ['SSH_PUBLIC_KEY_CONF_TEMP_FILE'] = true,
        ['SSH_PUBLIC_KEY_HASH_TEMP_FILE'] = true,
        ['WEAK_PWDDICT_FILE_PATH'] = true,
        ['DATA_HOME_PATH'] = true,
        ['SHM_PATH'] = true,
        ['SHM_TMP_PATH'] = true,
        ['KRB_KEYTABLE_SHM_PATH'] = true,
        ['WEAK_PWDDICT_FILE_SHM_PATH'] = true,
        ['SSH_PUBLIC_KEY_TEMP_FILE'] = true,
        ['ACCESS_CONFIG_FILE'] = true,
        ['IP_LOCK_PATH'] = true
    }
    for config_key, config_value in pairs(user_config) do
        local sn_value = skynet.getenv(config_key)
        if sn_value ~= nil then
            if path_key[config_key] then
                sn_value = iam_core.format_realpath(sn_value)
            end
            log:info('Update user_config %s from %s to %s', config_key, config_value, sn_value)
            user_config[config_key] = sn_value
        end
    end
end

-- 清理共享内存残留
local function remove_shm_data()
    -- iam interface
    local iam_shm_interface_table = {
        'bmc.kepler.SessionService.Session',
        'bmc.kepler.SessionService.Sessions'
    }
    for _, interface in pairs(iam_shm_interface_table) do
        local ok, _ = pcall(mdb_service.remove_shm_objects, nil, 'bmc.kepler.iam', interface)
        if not ok then
            log:error('Delete interface(%s) shm data failed.', interface)
        end
    end
end

function IamApp:ctor()
    update_config()
    remove_shm_data()

    SessionService.destroy()
    Authentication.destroy()
    KmcClient.destroy()
    AccountLock.destroy()
    remote_group_service.destroy()
    remote_group_collection.destroy()
    certificate_authentication.destroy()
    session_ipmi.destroy()
    account_service_ipmi.destroy()
    dump.destroy()
    ipmi_running_record.destroy()
    -- 持久化数据恢复注册
    self.db_upgrade = db_upgrade.new({['db'] = self.db, ['backup_db'] = self.local_db})
end

function IamApp:init()
    log:notice("iam app init start")
    IamApp.super.init(self)
    self:check_dependencies()
    self:register_rpc_methods()
    -- 密钥更新后,发出kmc加密密文更新信号,所有kmc加密密文须归一到此处进行密钥更新,更新后旧密钥删除.不更新会出现解密失败情况.
    self.key_mgmt_client = KmcClient.new(self.bus, function(domain_id, new_key_id)
        if not self.service_ready then
            log:info("service is not ready")
            return false
        end
        local ret, err = pcall(function()
            self.ldap_controller_collection.m_ldap_crypt_password_update:emit()
        end)
        if not ret then
            log:error("update ciphertext after key change error, %s", err)
            return false
        end
        return true
    end)
    local TaskManager = require 'infrastructure.task_manager'
    local FileTransfer = require 'infrastructure.file_transfer'
    self.task_manager = TaskManager.new(self.bus)
    FileTransfer.new(self.bus)
    iam_utils.new()
    -- 各服务加载
    self.service_ready = self:service_init()

    -- 协程: 会话管理
    self.session_service:session_monitor()

    self.authentication_service:foreach_check_user_lock_status()
    -- 注册用户管理IPMI接口, IPMI接口耗时较长, 协程注册
    skynet.fork_once(function()
        self:RegisterIpmiCustomCmd()
        self:RegisterIpmiSessionCmd()
        self:RegisterLdapIpmiCmd()
    end)
    -- 注册ORM管理对象, 支持无需主动save操作也可插入数据到数据库
    orm_object_manage.get_instance(self.db, self.bus):start()
    -- 注册CSR
    self:init_csr()

    -- 初始化平滑重启接口
    self:init_reboot()

    -- 初始化热复位重启接口
    self:init_reset()

    -- 日志一键导出接口
    intf_debug.on_dump(function(...)
        dump.new():log_dump(...)
    end)

    -- 配置导入导出和定制化入口
    config_handle.new()

    -- 监听资源树信号
    self:subscribe_signal()

    self:collection_garbage_init()
    
    log:notice("iam app init completed!")
end

function IamApp:subscribe_signal()
    -- 监听用户密码修改信号
    client:SubscribeManagerAccountsManagerAccountsPasswordChangedSignal(function(ctx, account_id)
        local account = self.account_cache:get_account_by_id(account_id)
        self.session_service:delete_session_by_username(account and account.UserName or '',
            IamEnum.SessionLogoutType.AccountConfigChange)
    end)
end

function IamApp:collection_garbage_init()
    skynet.fork_loop({ count = 0 }, function ()
        while true do
            skynet.sleep(2 * 60 * 100)
            collectgarbage('collect')
        end
    end)
end

-- 依赖检查
function IamApp:check_dependencies()
    if skynet.getenv('TEST_DATA_DIR') then
        return
    end
    local admin = mc_admin.new()
    admin:parse_dependency(utils_core.getcwd() .. '/mds/service.json')
    admin:check_dependency(self.bus)
end

-- 对接持久化数据恢复接口
function IamApp:recover_db(t_name, row)
    return self.db_upgrade:recover_db(t_name, row)
end

function IamApp:service_account_init()
    -- domain初始化
    self.role_cache = role_cache.new()
    self.account_cache = account_cache.new()
    self.authentication_config = authentication_config.new(self.db)
    self.account_lock = AccountLock.new()
    self.login_rule_cache = login_rule_cache.new()
    self.remote_groups_config = remote_groups_config.new(self.db)
    -- service初始化
    self.account_service_cache = account_service_cache.new()
    -- mdb初始化
    self.role_cache_mdb = role_cache_mdb.new(self.bus, self.role_cache)
    self.login_rule_cache_mdb = login_rule_cache_mdb.new(self.bus, self.login_rule_cache)
    self.account_cache_mdb = account_cache_mdb.new(self.bus, self.account_cache, self.account_lock)
    self.account_service_cache_mdb = account_service_cache_mdb.new(self.bus, self.account_service_cache)
    self.account_policy_cache = account_policy_cache.new()
end

function IamApp:service_authentication_init()
    self.authentication_service = Authentication.new(self.db)
    self.ldap_config = ldap_config.new(self.db)
    self.ldap_config_mdb = ldap_config_mdb.new(self.bus)
    self.ldap_controller_collection = ldap_controller_collection.new(self.db)
    self.ldap_controller_mdb = ldap_controller_mdb.new(self.bus)
    self.kerberos_config = kerberos_config.new(self.db)
    self.kerberos_config_mdb = kerberos_config_mdb.new(self.bus)
    self.remote_group_collection = remote_group_collection.new(self.db)
    self.remote_group_service = remote_group_service.new(self.db)
    self.remote_group_mdb = remote_group_mdb.new(self.bus)
    self.ldap_authentication = ldap_authentication.new(self.bus, self.db)
    self.inter_chassis_validator = inter_chassis_validator.new(self.db)
    self.certificate_authentication = certificate_authentication.new(self.db, self.inter_chassis_validator)
    self.certificate_authentication_mdb = certificate_authentication_mdb.new(self.bus)
    self.access_service = access_service.new(self.authentication_service, self.certificate_authentication)
end

function IamApp:service_session_init()
    self.session_service = SessionService.new(self.db, self.inter_chassis_validator)
    self.session_service:init()
    self.session_mdb = session_mdb.new(self.bus)
    self.session_mdb:regist_session_signals()
    self.sessions_mdb = sessions_mdb.new(self.bus)
    self.session_service_mdb = session_service_mdb.new(self.bus)
    self.session_service_mdb:regist_session_service_signals()
    self.authentication_mdb =  authentication_mdb.new(self.bus)
    self.remote_groups_mdb =  remote_groups_mdb.new(self.bus)
end

function IamApp:ipmi_interface_init()
    self.ipmi_running_record = ipmi_running_record.new()
    self.certificate_authentication_ipmi = certificate_authentication_ipmi.new()
    self.session_ipmi = session_ipmi.new()
    self.account_service_ipmi = account_service_ipmi.new()
    self.authentication_ipmi = authentication_ipmi.new()
    self.ldap_service_ipmi = ldap_service_ipmi.new(self.account_service_cache)
    self.remote_group_ipmi = remote_group_ipmi.new(self.account_service_cache)
    self.ldap_config_ipmi = ldap_config_ipmi.new(self.account_service_cache)
end

function IamApp:service_init()
    log:notice("iam class init start")
    -- init顺序: 账户->认证->会话
    self:service_account_init()
    self:service_authentication_init()
    self:service_session_init()
    self:ipmi_interface_init()
    log:notice("iam class init completed!")
    return true
end

function IamApp:init_reboot()
    reboot.on_prepare(function(...)
        return self:on_reboot_prepare(...)
    end)
    reboot.on_action(function(...)
        return self:on_reboot_action(...)
    end)
    reboot.on_cancel(function(...)
        self:on_reboot_cancel()
    end)
end

function IamApp:init_reset()
    reset.on_reset_prepare(function(...)
        return self:on_reset_prepare(...)
    end)
    reset.on_reset_action(function(...)
        return self:on_reset_action(...)
    end)
    reset.on_reset_cancel(function(...)
        self:on_reset_cancel()
    end)
end

function IamApp:on_reset_prepare()
    self.session_service:delete_all_session(nil, IamEnum.SessionLogoutType.SessionKickout,
        IamEnum.SessionType.All, IamEnum.IpType.All)
    log:info('All sessions were deleted due to a warm reset')
    return 0
end

function IamApp:on_reset_action()
    log:info('iam has no extra action for reset')
    return 0
end

function IamApp:n_reset_cancel()
    log:info('iam has no extra cancel for reset')
    return 0
end

function IamApp:on_reboot_prepare()
    log:info('Key updating must be ok before reboot')
    while true do
        if self.key_mgmt_client.m_key_update_done ~= true then
            -- 继承v2, 重启时密钥更新未完成, 延时10ms
            skynet.sleep(1)
        end
        break
    end
    log:info('iam has no extra preparation for reboot.')
    return 0
end

function IamApp:on_reboot_action()
    self.authentication_service:disable_account_lock_alarm_on_restart()
    log:info('iam has no extra action for reboot.')
    return 0
end

function IamApp:on_reboot_cancel()
    log:info('iam has no extra cancel for reboot.')
end

function IamApp:RegisterIpmiCustomCmd()
    -- 注册测试用户密码
    self:register_ipmi_cmd(ipmi_cmds.TestUserPassword, operation_logger.proxy(function(req, ctx)
        return self.account_service_ipmi:ipmi_test_account_password(req, ctx)
    end, 'TestUserPassword'))

    -- 注册支持OEM认证命令
    self:register_ipmi_cmd(ipmi_cmds.UserAuthentication, operation_logger.proxy(function(req, ctx)
        return self.authentication_ipmi:user_authentication(req, ctx)
    end, 'IpmiUserAuthentication'))

    -- 注册设置双因素认证状态
    self:register_ipmi_cmd(ipmi_cmds.SetTwoFactorAuthState, operation_logger.proxy(function(req, ctx)
        return self.certificate_authentication_ipmi:set_two_factor_auth_state(req, ctx)
    end, 'IpmiSetTwoFactorAuthState'))

    -- 注册获取双因素状态
    self:register_ipmi_cmd(ipmi_cmds.GetTwoFactorAuthState, function(req, ctx)
        return self.certificate_authentication_ipmi:get_two_factor_auth_state(req, ctx)
    end)

    -- 注册获取Token的ipmi接口 (redfish, sso)
    self:register_ipmi_cmd(ipmi_cmds.IpmiGetAuthToken, function(req, ctx)
        return self.session_ipmi:ipmi_get_auth_token(req, ctx)
    end)

    -- 设置KvmKey的ipmi接口
    self:register_ipmi_cmd(ipmi_cmds.SetKvmKey, operation_logger.proxy(function(req, ctx)
        return self.session_ipmi:ipmi_set_kvm_key(req, ctx)
    end, 'SetKvmKey'))

    -- 注册获取用户服务配置
    self:register_ipmi_cmd(ipmi_cmds.GetWebTimeOut, function(req, ctx)
        return self.session_ipmi:get_web_timeout(req, ctx)
    end)

    -- 注册设置用户服务配置
    self:register_ipmi_cmd(ipmi_cmds.SetWebTimeOut, operation_logger.proxy(function(req, ctx)
        return self.session_ipmi:set_web_timeout(req, ctx)
    end, 'SessionTimeout'))

    -- 注册测试Vnc密码
    self:register_ipmi_cmd(ipmi_cmds.CheckVncPassword, operation_logger.proxy(function(req, ctx)
        return self.authentication_ipmi:check_vnc_password(req, ctx)
    end, 'CheckVncPassword'))

    -- 注册销毁SSO Token
    self:register_ipmi_cmd(ipmi_cmds.DestorySSOToken, operation_logger.proxy(function(req, ctx)
        return self.session_ipmi:delete_sso_session(req, ctx)
    end, 'DeleteSession'))
end

function IamApp:RegisterLdapIpmiCmd()
    -- 注册设置LDAP服务器地址配置
    self:register_ipmi_cmd(ipmi_cmds.SetLdapHostAddr, function(req, ctx)
        return self.ldap_service_ipmi:ipmi_set_ldap_configuration(req, ctx, "LdapControllerHostAddr")
    end)

    -- 注册获取LDAP服务器地址配置
    self:register_ipmi_cmd(ipmi_cmds.GetLdapHostAddr, function(req, _)
        return self.ldap_service_ipmi:ipmi_get_ldap_configuration(req, "LdapControllerHostAddr")
    end)

    -- 注册设置LDAP域名配置
    self:register_ipmi_cmd(ipmi_cmds.SetLdapDomain, function(req, ctx)
        return self.ldap_service_ipmi:ipmi_set_ldap_configuration(req, ctx, "LdapControllerDomain")
    end)

    -- 注册获取LDAP域名配置
    self:register_ipmi_cmd(ipmi_cmds.GetLdapDomain, function(req, _)
        return self.ldap_service_ipmi:ipmi_get_ldap_configuration(req, "LdapControllerDomain")
    end)

    -- 注册设置LDAP使能配置
    self:register_ipmi_cmd(ipmi_cmds.SetLdapEnabled, function(req, ctx)
        return self.ldap_service_ipmi:ipmi_set_ldap_configuration(req, ctx, "LdapEnabled")
    end)

    -- 注册获取LDAP使能配置
    self:register_ipmi_cmd(ipmi_cmds.GetLdapEnabled, function(req, _)
        return self.ldap_service_ipmi:ipmi_get_ldap_configuration(req, "LdapEnabled")
    end)

    -- 注册获取RemoteGroup配置
    self:register_ipmi_cmd(ipmi_cmds.GetRemoteGroupConfiguration, function(req, _)
        return self.remote_group_ipmi:ipmi_get_remote_group_configuration(req)
    end)

    -- 注册设置RemoteGroup配置
    self:register_ipmi_cmd(ipmi_cmds.SetRemoteGroupConfiguration, function(req, ctx)
        return self.remote_group_ipmi:ipmi_set_remote_group_configuration(req, ctx)
    end)

    -- 注册获取Ldap配置
    self:register_ipmi_cmd(ipmi_cmds.GetLdapConfiguration, function(req, _)
        return self.ldap_config_ipmi:ipmi_get_ldap_configuration(req)
    end)

    -- 注册设置Ldap配置
    self:register_ipmi_cmd(ipmi_cmds.SetLdapConfiguration, function(req, ctx)
        return self.ldap_config_ipmi:ipmi_set_ldap_configuration(req, ctx)
    end)
end

function IamApp:RegisterIpmiSessionCmd()
    -- 获取会话相关配置信息
    self:register_ipmi_cmd(ipmi_cmds.GetSessionMode, function(req, ctx)
        return self.session_ipmi:get_session_mode(req, ctx)
    end)

    self:register_ipmi_cmd(ipmi_cmds.GetSessionTimeout, function(req, ctx)
        return self.session_ipmi:get_session_timeout(req, ctx)
    end)

    self:register_ipmi_cmd(ipmi_cmds.GetSessionMaxCount, function(req, ctx)
        return self.session_ipmi:get_session_max_count(req, ctx)
    end)

    -- 设置会话相关配置
    self:register_ipmi_cmd(ipmi_cmds.SetSessionMode, operation_logger.proxy(function(req, ctx)
        return self.session_ipmi:set_session_mode(req, ctx)
    end, 'SessionMode'))

    self:register_ipmi_cmd(ipmi_cmds.SetSessionTimeout, operation_logger.proxy(function(req, ctx)
        return self.session_ipmi:set_session_timeout(req, ctx)
    end, 'SessionTimeout'))

end

function IamApp:register_session_rpc_methods()
    self:ImplSessionSessionSessionDelete(operation_logger.proxy(function(obj, ctx, ...)
        local session_id = obj.values.SessionId
        return self.sessions_mdb:delete_session(ctx, session_id, ...)
    end, 'DeleteSession'))
    self:ImplSessionsSessionsNewSession(operation_logger.proxy(function(obj, ...)
        return self.sessions_mdb:new_session(...)
    end, 'NewSession'))
    self:ImplSessionsSessionsNewRemoteConsoleSession(operation_logger.proxy(function(obj, ...)
        return self.sessions_mdb:new_remote_console_session(...)
    end, 'NewRemoteConsoleSession'))
    self:ImplSessionsSessionsNewSessionBySSO(operation_logger.proxy(function(obj, ...)
        return self.sessions_mdb:new_session_by_sso(...)
    end, 'NewSessionBySSO'))
    self:ImplSessionsSessionsNewVNCSession(operation_logger.proxy(function (obj, ctx, ...)
        return self.sessions_mdb:new_vnc_session(ctx, ...)
    end, 'NewVNCSession'))
    self:ImplSessionsSessionsValidateSessionWithCsrf(function(obj, ...)
        return self:ValidateSessionWithCsrf(...)
    end)
    self:ImplSessionsSessionsValidateSession(function(obj, ...)
        return self:ValidateSession(...)
    end)
    self:ImplSessionsSessionsGetSessionLogoutType(function(obj, ...)
        return self:GetSessionLogoutType(...)
    end)
    self:ImplSessionsSessionsSessionHeartBeat(function(obj, ctx, ...)
        return self.session_service:update_session_active_time(...)
    end)
    self:ImplSessionsSessionsGetCLISessionList(function(obj, ...)
        return self:GetCLISessionList(...)
    end)
    self:ImplSessionsSessionsSetKvmKey(operation_logger.proxy(function(obj, ctx, ...)
        return self.sessions_mdb:set_kvm_key(ctx, ...)
    end, 'SetKvmKey'))
    self:ImplSessionsSessionsDeleteAllSessions(operation_logger.proxy(function(obj, ctx, session_type, logout_type)
        logout_type = IamEnum.SessionLogoutType.new(logout_type)
        session_type = IamEnum.SessionType.new(session_type)
        return self.session_service:delete_all_session(ctx, logout_type, session_type, IamEnum.IpType.All)
    end, 'DeleteAllSessions'))
    self:ImplSessionsSessionsNewSessionByCert(operation_logger.proxy(function(obj, ctx, ...)
        return self.session_service:new_session_by_cert(ctx, ...)
    end, 'MutualLogin'))
end

function IamApp:register_rpc_methods()
    self:ImplAuthenticationAuthenticationAuthenticate(operation_logger.proxy(function(obj, ...)
        return self.authentication_mdb:authenticate(...)
    end, 'Authenticate'))
    -- 设置LDAP域控制器绑定密码
    self:ImplLDAPControllerLDAPControllerSetBindDnPassword(operation_logger.proxy(function(obj, ctx, ...)
        local controller_id = string.match(obj.path, "/bmc/kepler/AccountService/LDAP/LDAPController/(%d+)")
        controller_id = tonumber(controller_id)
        return self.ldap_controller_collection:set_ldap_controller_bind_dn_psw(ctx, controller_id, ...)
    end, 'SetBindDnPassword'))
    -- 新增远程认证用户组
    self:ImplRemoteGroupsRemoteGroupsNew(operation_logger.proxy(function(obj, ctx, ...)
        return self.remote_group_service:new_remote_group(ctx, ...)
    end, 'NewRemoteGroup'))
    -- 删除远程认证用户组
    self:ImplRemoteGroupRemoteGroupDelete(operation_logger.proxy(function(obj, ctx, ...)
        local group_type, controller_id, controller_inner_id = string.match(obj.path,
            "/bmc/kepler/AccountService/RemoteGroups/(%w+)(%d)_(%d)")
        local group_id = string.format('%s%s_%s', group_type, controller_id, controller_inner_id)

        return self.remote_group_collection:delete_remote_group(ctx, group_id)
    end, 'DeleteRemoteGroup'))
    self:ImplKerberosKerberosImportKeyTable(operation_logger.proxy(function(obj, ctx, ...)
        return self.kerberos_config_mdb:import_key_table(...)
    end, 'ImportKeyTable'))
    self:ImplCertificateAuthenticationCertificateAuthenticationManageInterChassisWhitelist(operation_logger.proxy(function(obj, ctx, ...)
        return self.certificate_authentication:manage_inter_chassis_whitelist(ctx, ...)
    end, 'ManageInterChassisWhitelist'))
    self:register_session_rpc_methods()
end

-- 以下是RPC接口
function IamApp:ValidateSessionWithCsrf(ctx, SessionType, Token, CsrfToken)
    -- 枚举适配
    SessionType = IamEnum.SessionType.new(SessionType)

    return self.session_service:validate_session(SessionType, Token, CsrfToken)
end

function IamApp:ValidateSession(ctx, SessionType, Token)
    -- 枚举适配
    SessionType = IamEnum.SessionType.new(SessionType)

    return self.session_service:validate_session(SessionType, Token)
end

function IamApp:GetSessionLogoutType(ctx, SessionId)

    local log_type = self.session_service:get_session_logout_type(SessionId)
    
    return log_type:value()
end

-- 获取cli会话列表
function IamApp:GetCLISessionList()
    self.session_service:update_cli_online_session()
    local cli_session_list = self.session_service:get_cli_session_list()

    local resp_list = {}

    for i, info in ipairs(cli_session_list) do
        local cli_info = iam_type_sessions.CLISession.new(info.m_session_id, info.m_username,
            info.m_ip, iam_utils.convert_time_to_str(info.m_created_time),
            info.m_privilege, tostring(info.m_session_type))
        resp_list[i] = cli_info
    end
    return iam_type_sessions.GetCLISessionListRsp.new(resp_list):unpack(true)
end
-- csr自发现对象适配
function IamApp:init_csr()
    object_manage.on_add_object(self.bus, function(class_name, object, position)
        log:info("process iam csr object", class_name)
    end)
end


return IamApp
