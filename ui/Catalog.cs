using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text;
using System.Text.RegularExpressions;

namespace PKM {
internal enum Phase { Unconfirmed, Inherited, Active, Pending, ReadOnly, Invalid }
internal sealed class Row: Override {
    public string Name="",Previous="=",SavedAlias="",Actual="",Reason="",Context="global";
    public bool Editable,Pad,Poll,Stale,Unknown;
    public Phase Phase;
    public readonly List<Row> Risks=new List<Row>();
    public bool Changed=>Previous!=Target || Alias!=SavedAlias;
    public string Planned=>Target=="="?Original:Target;
    public string Label=>string.IsNullOrWhiteSpace(Alias)?Name:Alias;
    public void Revert(){ Target=Previous; Alias=SavedAlias; }
    public static bool Overlap(Row a,Row b) {
        if(a==b || a.Pad!=b.Pad || a.Planned=="OFF" || b.Planned=="OFF") return false;
        if(a.Context!="global" && b.Context!="global" && a.Context!=b.Context) return false;
        if(a.Poll || b.Poll) return a.Planned.Split('+').Last()==b.Planned.Split('+').Last();
        return a.Planned==b.Planned;
    }
}
internal sealed class Catalog {
    public const string Panel="PalScouter",Ring="RingOfMercyToggle";
    public const string PanelHash="5CF005E39FE54146AEB968886B81813BB7669508B3A5169CC52AA1C4502231C2";
    public const string RingHash="C522AB803739887A7AC7A9CD081F2997108771F7E860E2E5A2972D6DC8C34AD2";
    public readonly List<Row> Rows=new List<Row>();
    public readonly Settings Config;
    public readonly string Root,Mods,Game;
    public bool English,OnlineSnapshot,ManagerEnabled,Compatible;
    public string Language;
    readonly string session,log,order,ue;
    readonly Dictionary<string,List<string>> observed=new Dictionary<string,List<string>>();
    static string Read(string file,int max=1048576) {
        if(!File.Exists(file)) return "";
        using(var s=new FileStream(file,FileMode.Open,FileAccess.Read,FileShare.ReadWrite|FileShare.Delete)) {
            if(s.Length>max) return "";
            using(var rd=new StreamReader(s,Encoding.UTF8,true))return rd.ReadToEnd();
        }
    }
    static string Match(string text,string pattern) {
        var m=Regex.Matches(text,pattern,RegexOptions.Multiline|RegexOptions.CultureInvariant);
        return m.Count==1?m[0].Groups[1].Value:"";
    }
    static string Prop(string ini,string name) => Match(ini,@"^\s*"+Regex.Escape(name)+@"\s*=\s*([A-Za-z0-9_+.-]+)\s*$");
    static string Hash(string path) => Settings.Fingerprint(path);
    public string T(string cn,string en)=>English?en:cn;
    bool Enabled(string src) {
        if(Regex.IsMatch(order,@"(?m)^\s*"+Regex.Escape(src)+@"\s*:\s*0\s*$")) return false;
        return Regex.IsMatch(order,@"(?m)^\s*"+Regex.Escape(src)+@"\s*:\s*1\s*$") || File.Exists(Path.Combine(Mods,src,"enabled.txt"));
    }
    public Catalog(string root,string local,string lang=null) {
        Root=Path.GetFullPath(root).TrimEnd('\\');
        Mods=Path.GetDirectoryName(Root);
        ue=Path.GetDirectoryName(Mods);
        Game=Path.GetFullPath(Path.Combine(ue,@"..\..\.."));
        var acf=Read(Path.Combine(Game,@"..\..\appmanifest_1623730.acf"));
        var locale=Read(Path.Combine(Root,"culture.txt")).Trim();
        Language=lang ?? (locale.StartsWith("en",StringComparison.OrdinalIgnoreCase)?"en":
            locale.StartsWith("zh",StringComparison.OrdinalIgnoreCase)?"zh-Hans":
            acf.Contains("\"schinese\"")?"zh-Hans":acf.Contains("\"english\"")?"en":
            CultureInfo.CurrentUICulture.TwoLetterISOLanguageName=="zh"?"zh-Hans":"en");
        English=Language=="en";
        Config=new Settings(Root);
        order=Read(Path.Combine(Mods,"mods.txt"));
        ManagerEnabled=Enabled("PalKeyManager");
        Compatible=Hash(Path.Combine(ue,"UE4SS.dll"))=="3843D81A8280096B0DE3C750EEBF15507E374C250DC551CBF07E7BE7ACC1E2BA" &&
            Hash(Path.Combine(Game,@"Pal\Binaries\Win64\Palworld-Win64-Shipping.exe"))=="034664F448E5F425A3BC6418E333DFAE04671A861B9DFB699BB87E4BDB3AE1C2";
        session=Read(Path.Combine(Root,"session.log"));
        log=Read(Path.Combine(ue,"UE4SS.log"),16777216);
        var snap=Path.Combine(Root,"snapshot.tsv");
        OnlineSnapshot=ManagerEnabled && session.Contains("snapshot rows=") && !session.Contains("truncated") &&
            File.Exists(snap) && log.Contains("Mod 'PalKeyManager' has enabled.txt") &&
            File.GetLastWriteTimeUtc(snap)>=File.GetLastWriteTimeUtc(Path.Combine(Root,"dlls","main.dll")) &&
            File.GetLastWriteTimeUtc(snap)<=File.GetLastWriteTimeUtc(Path.Combine(Root,"session.log")).AddSeconds(2);
        var signatures=new Dictionary<string,List<string>>();
        if(OnlineSnapshot) foreach(var line in Read(snap).Split('\n').Skip(1)){
            string[] f=line.TrimEnd('\r').Split('\t');
            if(f.Length!=4 || !int.TryParse(f[0],out int vk) || !int.TryParse(f[1],out int mask))continue;
            string source=f[3].Length!=0?f[3]:"UE4SS ["+f[2]+"]";
            if(!observed.ContainsKey(source)) observed[source]=new List<string>();
            if(!signatures.ContainsKey(source)) signatures[source]=new List<string>();
            signatures[source].Add(f[0]+":"+f[1]+":"+f[2]);
            observed[source].Add(Chord.From(vk,mask));
        }
        AddPanel();
        var ringDir=Path.Combine(Mods,Ring);
        if(Enabled(Ring) && Directory.Exists(ringDir)) {
            bool match=Hash(Path.Combine(ringDir,@"Scripts\main.lua"))==RingHash;
            Supported(Ring,RingHash,"ToggleRing","Ring of Mercy Toggle","FIVE",match);
            if(match)Only(Ring,"Ring of Mercy Toggle","LB + L3",T("手柄组合轮询","Polled gamepad chord"),true);
        }
        AddAdapters();
        int serial=0;
        if(OnlineSnapshot) AddDirect(ref serial);
        AddOther(local);
        foreach(var value in Config.Values.Values) {
            if(value.Source==Override.LabelSource || Rows.Any(x=>x.Identity==value.Identity))continue;
            Rows.Add(new Row {Source=value.Source,Hash=value.Hash,Id=value.Id,Name=value.Id,
                Original=value.Original,Target=value.Target,Previous=value.Target,Alias=value.Alias,SavedAlias=value.Alias,
                Stale=true,Phase=Phase.Invalid,Reason=T("来源缺失或未启用","Missing or disabled source")});
        }
        if(observed.TryGetValue(Panel,out var all) && Rows.Any(x=>x.Source==Panel && x.Editable)) {
            AddNavigation(all);
        }
        foreach(var group in observed.OrderBy(g=>g.Key,StringComparer.Ordinal)) {
            if(group.Value.Count==0)continue;
            string fingerprint="";
            if(Regex.IsMatch(group.Key,@"^[A-Za-z0-9_-]{1,96}$")){
                string file=Path.Combine(Mods,group.Key,@"Scripts\main.lua");
                if(File.Exists(file) && new FileInfo(file).Length<=4194304) fingerprint=Hash(file);
            }
            AddUnknown(group.Key,group.Value,signatures[group.Key],fingerprint,
                File.GetLastWriteTimeUtc(snap).Ticks.ToString(CultureInfo.InvariantCulture),ref serial);
        }
        Conflicts();
    }
    // A user label describes an observed binding, never an executable action.
    internal void AddUnknown(string source,List<string> keys,List<string> signatures,string fingerprint,string sessionId,ref int serial) {
        string shape=string.Join(",",signatures.OrderBy(x=>x,StringComparer.Ordinal));
        foreach(var cluster in keys.GroupBy(x=>x).OrderBy(g=>g.Key,StringComparer.Ordinal)) {
            int occurrence=0;
            bool temporary=cluster.Count()!=1 || fingerprint=="";
            foreach(var key in cluster) {
                string scope=temporary?sessionId+"/"+(++occurrence):"stable";
                string token=string.Join("\n","Keyboard",source,fingerprint,shape,key,scope);
                string hash=Settings.Digest(Settings.Utf8.GetBytes(token));
                var item=Only(source,T("未知按键 ","Unknown key ")+(++serial).ToString(CultureInfo.InvariantCulture),key,
                    temporary?T("来源或同键回调无法唯一识别。别名仅对这次快照有效，不能改键。","Ambiguous binding. Rename for this snapshot only. Read-only key."):
                    T("别名标记本次观测到的按键。入口或注册组合变化后停止匹配。不能改键。","Labels this observed binding until its script or registration set changes. Read-only key."));
                item.Unknown=item.Observation=true;
                item.Hash=hash;
                item.Id=(temporary?"T":"U")+hash.Substring(0,40);
                item.Actual=key;
                if(Config.Values.TryGetValue(item.Identity,out var saved) && saved.Hash==hash)
                    item.Alias=item.SavedAlias=saved.Alias;
            }
        }
    }
    void AddNavigation(List<string> all) {
        var names=new Dictionary<string,string>{
            {"ESCAPE","Close picker or settings"},{"UP_ARROW","Settings focus up"},{"DOWN_ARROW","Settings focus down"},
            {"LEFT_ARROW","Settings value prev"},{"RIGHT_ARROW","Settings value next"},{"RETURN","Settings activate"},
            {"SHIFT+RETURN","Watchlist aim toggle"},{"SPACE","Picker space"},{"BACKSPACE","Picker backspace"}
        };
        foreach(var k in Chord.Keys.Where(p=>p.Key>=65 && p.Key<=90 || p.Key>=48 && p.Key<=57))
            names[k.Value]="Picker type "+k.Value;
        foreach(var pair in names) {
            if(!all.Remove(pair.Key)) continue;
            var picker=pair.Value.StartsWith("Picker ");
            var item=Only(Panel,pair.Value,pair.Key,T("入口指纹和注册快照，限菜单或选择器","Entry and snapshot. Menu or picker only."));
            item.Context=picker?"picker":"menu";
        }
    }
    void AddPanel(){
        string dir=Path.Combine(Mods,Panel);
        if(!Enabled(Panel) || !Directory.Exists(dir))return;
        string defaults=Path.Combine(dir,@"Scripts\config.lua");
        string user=Path.Combine(dir,"PalScouter.userconfig.lua");
        var text=Read(File.Exists(user)?user:defaults);
        var ids=new[]{"TogglePanel","ToggleSettings","CycleSort","ToggleCard","NextPage"};
        var labels=new[]{"Toggle nearby panel","Toggle settings modal","Cycle sort","Toggle aim card","Next page"};
        var keys=ids.Select(id=>Chord.Normalize(Match(text,@"^[ \t]*"+id+"[ \\t]*=[ \\t]*\"([a-zA-Z0-9_+]+)\"[ \\t]*,?[ \\t]*(?:--[^\\n]*)?\\r?$"))).ToArray();
        bool match=keys.All(k=>k!=null) && Hash(Path.Combine(dir,@"Scripts\main.lua"))==PanelHash &&
            Hash(defaults)=="77113382564FFBD8399340626AE0D1DD5332E93268015DF9308D5AD1F2DFF36D" &&
            Hash(Path.Combine(dir,@"dlls\main.dll"))=="37BA7E6FAB12D476CA9DE13500483A3C21062470FBC5262EE467EFBB5E8B0517";
        for(int i=0;i<ids.Length;i++) Supported(Panel,PanelHash,ids[i],labels[i],keys[i]??"?",match);
    }
    void AddDirect(ref int serial) {
        // Accept a complete single startup only. Reconcile every key (including
        // duplicates) against the snapshot before promoting a source to editable.
        var plans=Regex.Matches(session,@"(?m)^\d+ direct ([A-Za-z0-9_]{1,48}) ([A-F0-9]{64}) ([A-Za-z0-9_+= ]+)\r?$")
            .Cast<Match>().GroupBy(m=>m.Groups[1].Value).OrderBy(g=>g.Key,StringComparer.Ordinal);
        foreach(var group in plans){
            string owner=group.Key;
            if(group.Count()!=1 || !Enabled(owner) || Rows.Any(r=>r.Source==owner) ||
               Regex.Matches(session,@"(?m)^\d+ start "+Regex.Escape(owner)+@"\r?$").Count!=1)continue;
            var m=group.Single();
            string hash=m.Groups[2].Value;
            if(Hash(Path.Combine(Mods,owner,@"Scripts\main.lua"))!=hash)continue;
            if(owner=="PalboxAnywhere"){
                string scripts=Path.Combine(Mods,owner,"Scripts");
                string cfg=Hash(Path.Combine(scripts,"PalboxAnywhereConfig.lua"));
                if(cfg=="" || !session.Contains("settings "+owner+" "+cfg) ||
                   Hash(Path.Combine(scripts,"PalboxSelectorUI.lua"))!="E020099263F00E212EFCD480A4422B92DF49F771299B9574AE8975EB44BA1E28")continue;
            }
            var entries=m.Groups[3].Value.Split(' ').Select(s=>s.Split('=')).ToArray();
            if(entries.Length>64 || entries.Any(a=>a.Length!=2 ||
                !Regex.IsMatch(a[0],@"^(Local_[a-zA-Z_][a-zA-Z0-9_]{0,39}|Anon_[A-F0-9]{32})$") ||
                Chord.Normalize(a[1])!=a[1]) || entries.Select(a=>a[0]).Distinct().Count()!=entries.Length)continue;
            var remaining=observed.TryGetValue(owner,out var seen)?new List<string>(seen):new List<string>();
            bool exact=true;
            foreach(var pair in entries){
                string previous=PreviousRequest(owner+"/"+pair[0],pair[1]);
                if(previous==null || (previous!="OFF" && !remaining.Remove(previous))){exact=false;break;}
            }
            if(!exact || remaining.Count!=0)continue;
            foreach(var pair in entries){
                bool named=pair[0].StartsWith("Local_",StringComparison.Ordinal);
                string label=named?pair[0].Substring(6):T("未知按键 ","Unknown key ")+(++serial).ToString(CultureInfo.InvariantCulture);
                if(owner=="PalboxAnywhere")label=pair[0]=="Local_handle_open_key"?
                    T("打开终端","Open Palbox"):T("基地选择键","Select base");
                Supported(owner,hash,pair[0],label,pair[1],true,true);
                var row=Rows.Last();
                row.Reason=(owner=="PalboxAnywhere"?T("作者配置和具名回调。","Author settings and named callback. "):named?T("直接注册 · 名称来自局部函数。","Direct binding. Local function name. "):
                    T("直接注册 · 匿名函数体唯一，功能名未确认。","Direct binding. Unique anonymous callback, purpose unknown. "))+row.Reason;
            }
        }
    }
    string PreviousRequest(string action,string original){
        var found=Regex.Matches(log,@"\[PalKeyManager\] "+Regex.Escape(action)+" "+Regex.Escape(original)+@" -> ([A-Z0-9_+]+) requested");
        if(found.Count>1)return null;
        return found.Count==1?found[0].Groups[1].Value:original;
    }
    void Supported(string src,string hash,string id,string name,string key,bool matched,bool direct=false) {
        var row=new Row{Source=src,Hash=hash,Id=id,Name=name,Original=key,Target="=",Editable=matched && Compatible && ManagerEnabled};
        Rows.Add(row);
        bool current=Config.Values.TryGetValue(row.Identity,out var saved);
        if(current) {
            row.Alias=row.SavedAlias=saved.Alias;
            row.Previous=row.Target=saved.Target;
        }
        row.Stale=!matched || !Compatible || (current && (saved.Hash!=hash || saved.Original!=key));
        row.Reason=row.Stale?T("版本或原键已变，请恢复后重新选择","Version or original changed. Restore first"):
            !ManagerEnabled?T("模组未启用","Manager disabled"):T("启动时注册，原提示可能仍显示旧键","Startup registration. Old prompts may remain");
        if(row.Stale || !ManagerEnabled){row.Phase=Phase.Invalid;row.Editable=false;return;}
        bool started=OnlineSnapshot && Regex.IsMatch(session,@"(?m)^\d+ start "+Regex.Escape(src)+@"\r?$");
        if(!started) {
            row.Phase=current && row.Target!="="?Phase.Pending:Phase.Unconfirmed;
            return;
        }
        // A click stages a future value. Reconcile the previous launch against its own snapshot.
        string previous=PreviousRequest(direct?src+"/"+id:id,key);
        bool same=session.Contains("config "+Config.Checksum);
        if(previous==null){row.Phase=Phase.Unconfirmed;return;}
        if(previous=="OFF" || (observed.TryGetValue(src,out var keys) && keys.Remove(previous))) row.Actual=previous;
        if(row.Planned!=previous){
            row.Phase=same?Phase.Invalid:Phase.Pending;
            if(same) row.Reason=T("未匹配注册，检查原键和加载顺序","Registration not matched. Check source and order");
        }else if(row.Actual=="") row.Phase=Phase.Unconfirmed;
        else row.Phase=row.Target=="="?Phase.Inherited:Phase.Active;
    }
    Row Only(string src,string name,string key,string reason,bool pad=false,bool poll=false) {
        var row=new Row{Source=src,Id="",Name=name,Original=key,Target="=",Pad=pad,Poll=poll,Phase=Phase.ReadOnly,Reason=reason};
        Rows.Add(row);return row;
    }
    void AddAdapters() {
        var dir=Path.Combine(Root,"adapters");
        if(!Directory.Exists(dir))return;
        foreach(var file in Directory.GetFiles(dir,"*.pkma")){
            var d=Regex.Split(Read(file,512).Trim(),@"\s+");
            if(d.Length!=4 || d[0]!="FirstNamedBindV1" || !Regex.IsMatch(d[1],"^[A-Za-z0-9_]{1,48}$") ||
                d[1]!=Path.GetFileNameWithoutExtension(file) || !Regex.IsMatch(d[3],"^[A-Za-z0-9_]{1,48}$") ||
                !Regex.IsMatch(d[2],"^[0-9A-F]{64}$") || !Enabled(d[1]) || d[1]==Panel || d[1]==Ring || d[1]=="PKMProbeA")continue;
            string key=Config.Values.Values.FirstOrDefault(x=>x.Source==d[1] && x.Id==d[3])?.Original;
            if(key==null && observed.TryGetValue(d[1],out var found) && found.Count==1)key=Chord.Normalize(found[0]);
            if(key!=null) Supported(d[1],d[2],d[3],d[3],key,Hash(Path.Combine(Mods,d[1],@"Scripts\main.lua"))==d[2]);
        }
    }
    void AddOther(string local) {
        var dll=Path.Combine(Game,@"Pal\Binaries\Win64\dsound.dll");
        if(Hash(dll)=="23B3EA9363B6C05BA8C77ED1D8720F25A605F188754613D2B73C5849FCB2E276") {
            for(int i=5;i<=10;i++)Only("Palium",i==8?"Master":i==9?"Monitoring":i==10?"Preset":"F"+i,"F"+i,
                T("独立 DLL，可能忽略修饰键；当前运行状态未确认","Independent DLL may ignore modifiers. Runtime unconfirmed"),false,true);
        }
        string ini=Read(Path.Combine(local,@"Pal\Saved\Config\Windows\PalSquadAllOut.ini"));
        var general=Match(ini,@"^\[General\]\s*([^\[]*)");
        if(!Enabled("PalSquadAllOut") || Prop(general,"Enabled")!="true" ||
            Hash(Path.Combine(Mods,@"PalSquadAllOut\Scripts\main.lua"))!="34104C3C546668273E0C5C09DA29D013233CE6CE41E14301773A86E285827CBD") return;
        var reason=T("用户配置，蓝图实际触发未确认","User configuration. Blueprint dispatch unverified");
        ini=Match(ini,@"^\[Input\]\s*([^\[]*)");
        foreach(var id in new[]{"ToggleHud","ToggleSettings","ToggleSelected","Slot1","Slot2","Slot3","Slot4","Slot5","DeployAll","RecallAll","Regroup","Emergency","ControllerMenuChord"}){
            if(id=="ControllerMenuChord" && Prop(ini,"EnableControllerMenu")!="true") continue;
            if(id.StartsWith("Slot") && (Prop(ini,"EnablePlainHotkeys")!="true" || Prop(ini,"RequireSlotPrefix")!="false"))continue;
            string key=Prop(ini,id);
            if(key=="")continue;
            if(Regex.IsMatch(key,"^NumPad[0-9]$"))key=Chord.Keys[96+int.Parse(key.Substring(6))];
            Only("Pal Squad: All Out!",id,key,reason,id=="ControllerMenuChord");
        }
    }
    public void Conflicts(){
        foreach(var a in Rows){a.Risks.Clear();a.Risks.AddRange(Rows.Where(b=>Row.Overlap(a,b)));}
    }
    public void Commit(){
        var latest=new Settings(Root);
        if(latest.Checksum!=Config.Checksum) throw new IOException(T("配置已被修改，请刷新","Configuration changed. Refresh first"));
        var items=new List<Override>();
        foreach(var row in Rows) {
            if(row.Id=="" || (row.Target=="=" && row.Alias=="")) continue;
            if(row.Stale && Config.Values.TryGetValue(row.Identity,out var saved)) items.Add(saved);
            else items.Add(row);
        }
        // Don't discard labels when a mod is absent or its snapshot changed.
        items.AddRange(Config.Values.Values.Where(x=>x.Source==Override.LabelSource && (!OnlineSnapshot || !x.Id.StartsWith("T",StringComparison.Ordinal)) && !Rows.Any(r=>r.Identity==x.Identity)));
        Config.Save(items);
    }
}
}
