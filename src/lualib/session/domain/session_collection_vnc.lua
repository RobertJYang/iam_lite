local class = require 'mc.class'
local singleton = require 'mc.singleton'
local session_collection = require 'session.domain.session_collection'
local enum = require 'class.types.types'
local SessionCollectionVNC = class(session_collection)

function SessionCollectionVNC:ctor()
    self.session_type = enum.SessionType.new(5)
    self.session_type_string = "VNC"
end

function SessionCollectionVNC:init()
    SessionCollectionVNC.super.init(self)
end

return singleton(SessionCollectionVNC)
