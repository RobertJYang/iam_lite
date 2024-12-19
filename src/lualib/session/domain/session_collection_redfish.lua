local class = require 'mc.class'
local singleton = require 'mc.singleton'
local session_collection = require 'session.domain.session_collection'
local enum = require 'class.types.types'
local SessionCollectionRedfish = class(session_collection)

function SessionCollectionRedfish:ctor()
    self.session_type = enum.SessionType.new(1)
    self.session_type_string = "Redfish"
end

function SessionCollectionRedfish:init()
    SessionCollectionRedfish.super.init(self)
end

return singleton(SessionCollectionRedfish)
