-- The blueprint delivers raw events. Only translate the chord passed to the
-- mod's own action lookup, after a successful binding synchronization.
local loadModule=rawget(_G,"require")
if type(loadModule)~="function" or type(package)~="table" or type(package.preload)~="table"
    or type(package.loaded)~="table" or not debug or not debug.getupvalue then return end

local function plain(value)
    return type(value)=="table" and getmetatable(value)==nil
end

local function identifier(value)
    return type(value)=="string" and #value<=44 and value:match("^[A-Za-z_][A-Za-z0-9_]*$")
end

local function encode(chord)
    local key=keys[chord.key.virtual_key]
    assert(key and key[2]==chord.key.ue_name and chord.command==false)
    assert(type(chord.canonical)=="string" and chord.canonical~="")
    return (chord.ctrl and "CONTROL+" or "")..(chord.alt and "ALT+" or "")..
        (chord.shift and "SHIFT+" or "")..key[1]
end

local function enabled(config)
    return plain(config) and config.Enabled~=false and config.EnablePlainHotkeys==true and config.RequireSlotPrefix==false
end

local function build(instance,api,lookup)
    local config=instance.config
    assert(enabled(config))
    local actions=api.actions()
    assert(plain(actions) and #actions>0 and #actions<=64)
    local state={instance=instance,config=config,values={},routes={}}
    local rows,originals,ids={},{},{}
    for _,action in ipairs(actions) do
        assert(plain(action) and identifier(action.id) and identifier(action.config_key))
        local id="Map_"..action.id
        local field=action.config_key
        assert(not ids[id] and not state.values[field] and type(config[field])=="string")
        local chord=api.chord_for_config(config,field)
        local base=encode(chord)
        local name=chord.canonical
        assert(not originals[name] and lookup(instance,name)==action)
        state.values[field]=config[field]
        originals[name]=true
        ids[id]=true
        local change=request[id]
        local target=base
        local destination=name
        if change and change.base==base then
            target=change.target
            if target~="OFF" then
                local m=change.mask
                local current=api.from_ue(keys[change.vk][2],m&65536~=0,m&131072~=0,m&262144~=0,false)
                assert(encode(current)==target)
                destination=current.canonical
            end
        end
        if target~="OFF" then
            assert(not state.routes[destination])
            state.routes[destination]=name
        end
        local label=identifier(action.selector) and action.selector or action.id
        rows[#rows+1]=table.concat({id,label,base,target},",")
    end
    -- A mod may handle shortcuts it doesn't expose in actions(). Check only
    -- new destinations, after collecting all originals so swaps still work.
    for destination in pairs(state.routes) do
        assert(originals[destination] or lookup(instance,destination)==nil)
    end
    for name in pairs(originals) do
        if not state.routes[name] then state.routes[name]=false end
    end
    assert(#rows==#actions)
    state.receipt=#rows.." "..table.concat(rows," ")
    return state
end

local function attach(input,api)
    if not plain(input) or input.__index~=input or not plain(api) then return end
    local lookup,sync=input._action_for_chord,input.sync_bindings
    if type(lookup)~="function" or type(sync)~="function" or type(api.actions)~="function" or
        type(api.from_ue)~="function" or type(api.chord_for_config)~="function" then return end
    local shared=false
    for i=1,16 do
        local name,value=debug.getupvalue(lookup,i)
        if not name then break end
        if value==api then shared=true;break end
    end
    if not shared then return end
    local active,previous
    local function publish(state)
        active=state
        local receipt=state and state.receipt or "invalid"
        if receipt~=previous then
            pcall(print,"[PalKeyManager] keymap "..source.." "..session.." "..receipt.."\n")
            previous=receipt
        end
    end
    local function matches(self)
        if self.config~=active.config or not enabled(self.config) then return false end
        for field,value in pairs(active.values) do
            if self.config[field]~=value then return false end
        end
        return true
    end
    input.sync_bindings=function(self,...)
        active=nil
        local function complete(...)
            if (...)==true and getmetatable(self)==input then
                local ok,state=pcall(build,self,api,lookup)
                if ok then publish(state);return ... end
            end
            publish(nil)
            return ...
        end
        return complete(sync(self,...))
    end
    input._action_for_chord=function(self,chord,...)
        if active and active.instance==self then
            if matches(self) then
                local translated=active.routes[chord]
                if translated==false then return nil end
                if translated then chord=translated end
            else
                publish(nil)
            end
        end
        return lookup(self,chord,...)
    end
end

local function scoped(name,...)
    local prefix=type(name)=="string" and name:match("^([%w_.]+)%.input$")
    if not prefix or rawget(_G,"require")~=scoped or type(package.preload[name])~="function" or
       type(package.preload[prefix..".keybinds"])~="function" then return loadModule(name,...) end
    rawset(_G,"require",loadModule)
    local function loaded(input,...)
        if package.loaded[name]==input then pcall(attach,input,package.loaded[prefix..".keybinds"]) end
        return input,...
    end
    return loaded(loadModule(name,...))
end
rawset(_G,"require",scoped)
