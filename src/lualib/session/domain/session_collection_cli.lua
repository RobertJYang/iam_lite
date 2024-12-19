local class = require 'mc.class'
local singleton = require 'mc.singleton'
local session_collection = require 'session.domain.session_collection'
local enum = require 'class.types.types'

local SessionCollectionCLI = class(session_collection)

function SessionCollectionCLI:ctor()
    self.session_type = enum.SessionType.new(2)
    self.session_type_string = "CLI"
end

function SessionCollectionCLI:init()
    SessionCollectionCLI.super.init(self)
end

return singleton(SessionCollectionCLI)
