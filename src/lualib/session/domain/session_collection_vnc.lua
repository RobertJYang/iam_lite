-- Copyright (c) 2024 Huawei Technologies Co., Ltd.
-- openUBMC is licensed under Mulan PSL v2.
-- You can use this software according to the terms and conditions of the Mulan PSL v2.
-- You may obtain a copy of Mulan PSL v2 at:
--          http://license.coscl.org.cn/MulanPSL2
-- THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
-- EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
-- MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
-- See the Mulan PSL v2 for more details.
local class = require 'mc.class'
local singleton = require 'mc.singleton'
local session_collection = require 'session.domain.session_collection'
local enum = require 'class.types.types'

local session = require 'session.domain.session'
local SessionCollectionVNC = class(session_collection)

function SessionCollectionVNC:ctor()
    self.session_type = enum.SessionType.new(5)
    self.session_type_string = "VNC"
end

function SessionCollectionVNC:init()
    SessionCollectionVNC.super.init(self)
end

function SessionCollectionVNC:create(account, password, create_session_mode, ip)
    local session_obj = session.new(account, password, ip, self.session_type_string)
    table.insert(self.collection, session_obj)
    return session_obj
end

return singleton(SessionCollectionVNC)
