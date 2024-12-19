local vos = require 'utils.vos'

local SessionUtils = {}
local SESSION_TOKEN_LEN = 32
function SessionUtils.generate_token()
    local random_string = vos.get_random_array(SESSION_TOKEN_LEN):gsub('.', function(s)
        return string.format('%02x', s:byte())
    end)
    return random_string
end

function SessionUtils.generate_session_id(token)
    return vos.compute_checksum(vos.G_CHECKSUM_SHA256, token):sub(1, 24)
end

return SessionUtils
