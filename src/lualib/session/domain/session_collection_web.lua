local class = require 'mc.class'
local singleton = require 'mc.singleton'
local session_collection = require 'session.domain.session_collection'
local enum = require 'class.types.types'
local SessionCollectionWeb = class(session_collection)

function SessionCollectionWeb:ctor()
    self.session_type = enum.SessionType.new(0)
    self.session_type_string = "GUI"
end

function SessionCollectionWeb:init()
    SessionCollectionWeb.super.init(self)
end

return singleton(SessionCollectionWeb)
