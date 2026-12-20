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
    public bool Editable,Pad,Poll,Stale,Unknown,ActionMap;
    public bool Simple=>Id!=null && (Id.StartsWith("Poll_",StringComparison.Ordinal) || Blueprint);
    public bool Blueprint=>Id!=null && Id.StartsWith("BPKey_",StringComparison.Ordinal);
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
    public const string Panel="PalScouter",Ring="RingOfMercyToggle",AutoPick="AutoPick2";
    public const string PanelHash="5CF005E39FE54146AEB968886B81813BB7669508B3A5169CC52AA1C4502231C2";
    public const string RingHash="C522AB803739887A7AC7A9CD081F2997108771F7E860E2E5A2972D6DC8C34AD2";
    public const string AutoPickHash="6B4D5F0CFEE0235B8A6AF802CB3697194E6813820B20A419C124657A3ED2E76A";
    public readonly List<Row> Rows=new List<Row>();
    public readonly Settings Config;
    public readonly string Root,Mods,Game;
    public bool English,OnlineSnapshot,ManagerEnabled,Compatible;
    public string Language;
    readonly string session,log,order,ue;
    readonly Dictionary<string,List<string>> observed=new Dictionary<string,List<string>>();
    static string ReadRaw(string file,int max=1048576) {
        try {
            if(!File.Exists(file)) return "";
            using(var s=new FileStream(file,FileMode.Open,FileAccess.Read,FileShare.ReadWrite|FileShare.Delete)) {
                if(s.Length>max) return "";
                using(var rd=new StreamReader(s,Encoding.UTF8,true))return rd.ReadToEnd();
            }
        } catch(IOException) { return ""; }
        catch(UnauthorizedAccessException) { return ""; }
        catch(ArgumentException) { return ""; }
    }
    static string Match(string text,string pattern) {
        var m=Regex.Matches(text,pattern,RegexOptions.Multiline|RegexOptions.CultureInvariant);
        return m.Count==1?m[0].Groups[1].Value:"";
    }
    static string Prop(string ini,string name) => Match(ini,@"^\s*"+Regex.Escape(name)+@"\s*=\s*([A-Za-z0-9_+.-]+)\s*$");
    string AnchorFor(string path) {
        try {
            string full=Path.GetFullPath(path);
            foreach(string anchor in new[]{Mods,ue,Game}) {
                if(string.IsNullOrEmpty(anchor)) continue;
                string a=Path.GetFullPath(anchor).TrimEnd('\\','/');
                if(full.Equals(a,StringComparison.OrdinalIgnoreCase) ||
                   full.StartsWith(a+Path.DirectorySeparatorChar,StringComparison.OrdinalIgnoreCase)) return anchor;
            }
        } catch(Exception) { }
        return null;
    }
    string Read(string file,int max=1048576) {
        string anchor=AnchorFor(file);
        if(anchor!=null && !Settings.PathChainSafe(anchor,file)) return "";
        return ReadRaw(file,max);
    }
    string Hash(string path) {
        string anchor=AnchorFor(path);
        if(anchor!=null && !Settings.PathChainSafe(anchor,path)) return "";
        return Settings.TryFingerprint(path,anchor);
    }
    static DateTime Stamp(string path) {
        try { return File.Exists(path)?File.GetLastWriteTimeUtc(path):DateTime.MinValue; }
        catch(Exception) { return DateTime.MinValue; }
    }
    public string T(string cn,string en)=>English?en:cn;
    bool Enabled(string src) {
        if(Regex.IsMatch(order,@"(?m)^\s*"+Regex.Escape(src)+@"\s*:\s*0\s*$")) return false;
        return Regex.IsMatch(order,@"(?m)^\s*"+Regex.Escape(src)+@"\s*:\s*1\s*$") || File.Exists(Path.Combine(Mods,src,"enabled.txt"));
    }
    internal static string PreferredLanguage(string root) {
        var preference=ReadRaw(Path.Combine(root,"language.txt"),8);
        if(preference=="en" || preference=="zh-Hans")return preference;
        return CultureInfo.CurrentUICulture.TwoLetterISOLanguageName=="zh"?"zh-Hans":"en";
    }
    public Catalog(string root,string local,string lang=null,bool? compatible=null) {
        Root=Path.GetFullPath(root).TrimEnd('\\');
        Mods=Path.GetDirectoryName(Root);
        ue=Path.GetDirectoryName(Mods);
        Game=Path.GetFullPath(Path.Combine(ue,@"..\..\.."));
        Language=lang ?? PreferredLanguage(Root);
        English=Language=="en";
        Config=new Settings(Root);
        order=Read(Path.Combine(Mods,"mods.txt"));
        ManagerEnabled=Enabled("PalKeyManager");
        Compatible=compatible ?? (Hash(Path.Combine(ue,"UE4SS.dll"))=="3843D81A8280096B0DE3C750EEBF15507E374C250DC551CBF07E7BE7ACC1E2BA" &&
            Hash(Path.Combine(Game,@"Pal\Binaries\Win64\Palworld-Win64-Shipping.exe"))=="034664F448E5F425A3BC6418E333DFAE04671A861B9DFB699BB87E4BDB3AE1C2");
        session=Read(Path.Combine(Root,"session.log"));
        log=Read(Path.Combine(ue,"UE4SS.log"),16777216);
        var snap=Path.Combine(Root,"snapshot.tsv");
        DateTime snapTime=Stamp(snap),dllTime=Stamp(Path.Combine(Root,"dlls","main.dll")),sessionTime=Stamp(Path.Combine(Root,"session.log"));
        OnlineSnapshot=ManagerEnabled &&
            File.Exists(snap) && log.Contains("Mod 'PalKeyManager' has enabled.txt") &&
            snapTime!=DateTime.MinValue && sessionTime!=DateTime.MinValue &&
            snapTime>=dllTime && snapTime<=sessionTime.AddSeconds(2);
        var signatures=new Dictionary<string,List<string>>();
        bool verifiedSnapshot=false;
        if(OnlineSnapshot) {
            // A late registration can publish a new TSV in the same session.
            // Only its last publication may authorize edits, including after a failed scan.
            string latest=session.Split('\n').LastOrDefault(s=>Regex.IsMatch(s,@"^\d+ snapshot\b"))??"";
            var publication=Regex.Match(latest,@"^\d+ snapshot rows=(\d+)(?: us=\d+)?(?: sha256=([A-F0-9]{64}))?\r?$");
            string text=Read(snap);
            if(!publication.Success || !int.TryParse(publication.Groups[1].Value,out int declaredRows) ||
               Regex.Matches(session,@"(?m)^\d+ config ").Count>1 ||
               Regex.Matches(session,@"(?m)^\d+ start PalKeyManager\r?$").Count>1 ||
               (publication.Groups[2].Success && publication.Groups[2].Value!=Settings.Digest(Settings.Utf8.GetBytes(text))) ||
               !ParseSnapshot(text,signatures,observed,out int parsedRows) || parsedRows!=declaredRows) {
                OnlineSnapshot=false;
                signatures.Clear(); observed.Clear();
            }else verifiedSnapshot=publication.Groups[2].Success;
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
        if(verifiedSnapshot) AddSites(signatures);
        if(verifiedSnapshot && Regex.Matches(session,@"(?m)^\d+ start PalKeyManager\r?$").Count==1 &&
           !Regex.IsMatch(session,@"(?m)^\d+ stop PalKeyManager\r?$")){
            AddRoutes(signatures);
            AddActionMaps();
        }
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
                if(File.Exists(file)) { try { if(new FileInfo(file).Length<=4194304) fingerprint=Hash(file); } catch(Exception) { } }
            }
            AddUnknown(group.Key,group.Value,signatures[group.Key],fingerprint,
                snapTime.Ticks.ToString(CultureInfo.InvariantCulture),ref serial);
        }
        Conflicts();
    }
    static bool ParseSnapshot(string text,Dictionary<string,List<string>> signatures,
        Dictionary<string,List<string>> observed,out int rowCount) {
        rowCount=0;
        if(string.IsNullOrEmpty(text) || !text.EndsWith("\n",StringComparison.Ordinal)) return false;
        string[] lines=text.Substring(0,text.Length-1).Split('\n');
        if(lines.Length<1 || lines[0].TrimEnd('\r')!="vk\tmask\tkind\tsource") return false;
        for(int i=1;i<lines.Length;i++) {
            string line=lines[i].TrimEnd('\r');
            string[] f=line.Split('\t');
            if(f.Length!=4) return false;
            if(!int.TryParse(f[0],NumberStyles.None,CultureInfo.InvariantCulture,out int vk) || vk<1 || vk>254) return false;
            if(!int.TryParse(f[1],NumberStyles.None,CultureInfo.InvariantCulture,out int mask) ||
               mask<0 || (mask&~0x70000)!=0) return false;
            if(!int.TryParse(f[2],NumberStyles.None,CultureInfo.InvariantCulture,out int kind) || kind<0) return false;
            if(f[3].Length!=0 && (f[3]!=f[3].Trim() || f[3].Any(ch=>char.IsControl(ch)))) return false;
            if(f[3]=="AutoPick2" && kind!=1) return false;
            string source=f[3].Length!=0?f[3]:"UE4SS ["+f[2]+"]";
            if(!observed.ContainsKey(source)) observed[source]=new List<string>();
            if(!signatures.ContainsKey(source)) signatures[source]=new List<string>();
            signatures[source].Add(f[0]+":"+f[1]+":"+f[2]);
            observed[source].Add(Chord.From(vk,mask));
        }
        rowCount=lines.Length-1;
        return true;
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
    bool UniqueSettings(string owner,string expected) {
        var found=new List<string>();
        foreach(string raw in session.Split('\n')) {
            string line=raw.TrimEnd('\r');
            if(line.IndexOf("settings "+owner,StringComparison.Ordinal)<0) continue;
            var match=Regex.Match(line,@"^\d+ settings "+Regex.Escape(owner)+@" ([0-9A-F]{64})$");
            if(!match.Success) return false;
            found.Add(match.Groups[1].Value);
        }
        return found.Count==1 && found[0]==expected;
    }
    static List<string> AutoPickTokens(string text) {
        var tokens=new List<string>();
        int i=text.StartsWith("\uFEFF",StringComparison.Ordinal)?1:0;
        while(i<text.Length) {
            char c=text[i];
            if(c==' '||c=='\t'||c=='\r'||c=='\n') { i++; continue; }
            if(c=='-' && i+1<text.Length && text[i+1]=='-') {
                i+=2;
                if(i<text.Length && text[i]=='[') return null;
                while(i<text.Length && text[i]!='\n' && text[i]!='\r') i++;
                continue;
            }
            if(c=='"'||c=='\'') {
                int start=i; char quote=c; i++;
                while(i<text.Length && text[i]!=quote) {
                    if(text[i]=='\\'||text[i]=='\r'||text[i]=='\n') return null;
                    i++;
                }
                if(i>=text.Length) return null;
                i++;
                tokens.Add(text.Substring(start,i-start));
                continue;
            }
            if(char.IsLetter(c)||c=='_') {
                int start=i;
                while(i<text.Length && (char.IsLetterOrDigit(text[i])||text[i]=='_')) i++;
                tokens.Add(text.Substring(start,i-start));
                continue;
            }
            if(char.IsDigit(c)) {
                int start=i;
                while(i<text.Length && char.IsDigit(text[i])) i++;
                if(i<text.Length && text[i]=='.') {
                    i++;
                    int frac=i;
                    while(i<text.Length && char.IsDigit(text[i])) i++;
                    if(i==frac) return null;
                }
                if(i<text.Length && (char.IsLetter(text[i])||text[i]=='_'||text[i]=='.')) return null;
                tokens.Add(text.Substring(start,i-start));
                continue;
            }
            if(c=='='||c=='{'||c=='}'||c==','||c==';') { tokens.Add(c.ToString()); i++; continue; }
            return null;
        }
        return tokens;
    }
    static string AutoPickBase(string text) {
        var tokens=AutoPickTokens(text);
        if(tokens==null) return null;
        int p=0;
        var values=new Dictionary<string,string>();
        bool wrapped=false;
        string alias=null;
        if(p<tokens.Count && tokens[p]=="local") {
            p++;
            if(p>=tokens.Count || !Regex.IsMatch(tokens[p],@"^[A-Za-z_][A-Za-z0-9_]*$")) return null;
            alias=tokens[p++];
            if(p>=tokens.Count || tokens[p++]!="=" || p>=tokens.Count || tokens[p++]!="{") return null;
            wrapped=true;
        } else {
            if(p>=tokens.Count || tokens[p++]!="return" || p>=tokens.Count || tokens[p++]!="{") return null;
        }
        while(p<tokens.Count && tokens[p]!="}") {
            if(!Regex.IsMatch(tokens[p],@"^[A-Za-z_][A-Za-z0-9_]*$")) return null;
            string key=tokens[p++];
            if(values.ContainsKey(key) || p>=tokens.Count || tokens[p++]!="=" || p>=tokens.Count) return null;
            string token=tokens[p++];
            if(token.Length>=2 && (token[0]=='"'||token[0]=='\'')) {
                if(token.Length>42 || token[token.Length-1]!=token[0]) return null;
                string content=token.Substring(1,token.Length-2);
                if(content.Length<1 || content.Length>40 || !Regex.IsMatch(content,@"^[A-Za-z0-9_]+$")) return null;
                values[key]=content;
            } else if(token=="true" || token=="false") {
                values[key]="#bool";
            } else if(Regex.IsMatch(token,@"^[0-9]+(?:\.[0-9]+)?$")) {
                values[key]="#number";
            } else return null;
            if(p<tokens.Count && tokens[p]==",") { p++; continue; }
            if(p<tokens.Count && tokens[p]=="}") break;
            return null;
        }
        if(p>=tokens.Count || tokens[p++]!="}") return null;
        if(wrapped) {
            if(p<tokens.Count && tokens[p]==";") p++;
            if(p+1>=tokens.Count || tokens[p]!="return" || tokens[p+1]!=alias) return null;
            p+=2;
            if(p<tokens.Count && tokens[p]==";") p++;
        } else if(p<tokens.Count && tokens[p]==";") p++;
        if(p!=tokens.Count || values.Count!=5) return null;
        foreach(string id in new[]{"DELAY_TIME","DEFAULT_RADIUS","AUTO_PICKUP_RADIUS"})
            if(!values.TryGetValue(id,out string number) || number!="#number") return null;
        if(!values.TryGetValue("TOGGLE_KEY",out string keyValue) || keyValue.StartsWith("#",StringComparison.Ordinal) ||
           !values.TryGetValue("TOGGLE_MODIFIER",out string mod) ||
           (mod!="CONTROL" && mod!="ALT" && mod!="SHIFT")) return null;
        string chord=mod+"+"+keyValue;
        return Chord.Normalize(chord)==chord?chord:null;
    }
    void AddDirect(ref int serial) {
        // Accept a complete single startup only. Reconcile every key (including
        // duplicates) against the snapshot before promoting a source to editable.
        var plans=Regex.Matches(session,@"(?m)^\d+ direct ([A-Za-z0-9_-]{1,48}) ([A-F0-9]{64}) ([A-Za-z0-9_+= ]+)\r?$")
            .Cast<Match>().GroupBy(m=>m.Groups[1].Value).OrderBy(g=>g.Key,StringComparer.Ordinal);
        foreach(var group in plans){
            string owner=group.Key;
            if(group.Count()!=1 || !Enabled(owner) || Rows.Any(r=>r.Source==owner) ||
               Regex.Matches(session,@"(?m)^\d+ start "+Regex.Escape(owner)+@"\r?$").Count!=1)continue;
            var m=group.Single();
            string hash=m.Groups[2].Value;
            if(Hash(Path.Combine(Mods,owner,@"Scripts\main.lua"))!=hash)continue;
            string rowHash=hash;
            string expectedBase=null;
            if(owner=="PalboxAnywhere"){
                string scripts=Path.Combine(Mods,owner,"Scripts");
                string cfg=Hash(Path.Combine(scripts,"PalboxAnywhereConfig.lua"));
                if(cfg=="" || !UniqueSettings(owner,cfg) ||
                   Hash(Path.Combine(scripts,"PalboxSelectorUI.lua"))!="E020099263F00E212EFCD480A4422B92DF49F771299B9574AE8975EB44BA1E28")continue;
            } else if(owner.Equals(AutoPick,StringComparison.OrdinalIgnoreCase)){
                if(owner!=AutoPick || !NoDescriptor(owner))continue;
                string scripts=Path.Combine(Mods,owner,"Scripts");
                string cfgPath=Path.Combine(scripts,"config.lua");
                string cfg=Hash(cfgPath);
                if(hash!=AutoPickHash || cfg=="" || !UniqueSettings(owner,cfg) ||
                   Hash(Path.Combine(scripts,"main.lua"))!=AutoPickHash)continue;
                string cfgText=Read(cfgPath,16384);
                expectedBase=AutoPickBase(cfgText);
                if(expectedBase==null)continue;
                rowHash=Settings.BindingHash(AutoPickHash,cfg);
            }
            var entries=m.Groups[3].Value.Split(' ').Select(s=>s.Split('=')).ToArray();
            if(entries.Length>64 || entries.Any(a=>a.Length!=2 ||
                !(Regex.IsMatch(a[0],@"^(Local_[a-zA-Z_][a-zA-Z0-9_]{0,39}|Anon_[A-F0-9]{32})$") ||
                  (owner==AutoPick && a[0]=="ToggleAutoPick")) ||
                Chord.Normalize(a[1])!=a[1]) || entries.Select(a=>a[0]).Distinct().Count()!=entries.Length)continue;
            if(owner==AutoPick && (entries.Length!=1 || entries[0][0]!="ToggleAutoPick"))continue;
            if(owner==AutoPick && (expectedBase==null || entries[0][1]!=expectedBase))continue;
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
                else if(owner==AutoPick)label=T("自动拾取开关","Auto-pick toggle");
                Supported(owner,rowHash,pair[0],label,pair[1],true,true);
                var row=Rows.Last();
                row.Reason=(owner=="PalboxAnywhere"?T("作者配置和具名回调。","Author settings and named callback. "):
                    owner==AutoPick?T("作者配置键和固定匿名回调。","Author settings key and fixed anonymous callback. "):named?T("直接注册 · 名称来自局部函数。","Direct binding. Local function name. "):
                    T("直接注册 · 匿名函数体唯一，功能名未确认。","Direct binding. Unique anonymous callback, purpose unknown. "))+row.Reason;
            }
        }
    }
    // Same sorted list and limits as siteSettings in the native reader.
    string SiteSettings(string scripts,bool modules=false){
        if(!Settings.PathChainSafe(Mods,scripts))return "";
        try {
            var files=new SortedDictionary<string,string>(StringComparer.Ordinal);
            long bytes=0;
            int visited=0;
            bool Scan(string folder,int depth){
                foreach(string path in Directory.EnumerateFileSystemEntries(folder)){
                    var attributes=File.GetAttributes(path);
                    if(modules && (++visited>1024 || depth>5 || (attributes&FileAttributes.ReparsePoint)!=0))return false;
                    if((attributes&FileAttributes.Directory)!=0){
                        if(modules && !Scan(path,depth+1))return false;
                        continue;
                    }
                    string name=path.Substring(scripts.Length+1).Replace('\\','/');
                    if(!Path.GetExtension(name).Equals(".lua",StringComparison.OrdinalIgnoreCase) ||
                       name.Equals("main.lua",StringComparison.OrdinalIgnoreCase))continue;
                    if(files.Count>=64 || !Regex.IsMatch(name,@"\A[A-Za-z0-9_./ -]+\z") ||
                       (attributes&FileAttributes.ReparsePoint)!=0 || (bytes+=new FileInfo(path).Length)>2097152)return false;
                    string hash=Hash(path);
                    if(hash=="")return false;
                    files.Add(name,hash);
                }
                return true;
            }
            if(!Scan(scripts,0))return "";
            string data=string.Concat(files.Select(pair=>pair.Key+":"+pair.Value+"\n"));
            return files.Count==0?"-":Settings.Digest(Settings.Utf8.GetBytes(data));
        } catch(IOException){return "";}
        catch(UnauthorizedAccessException){return "";}
    }
    void AddActionMaps(){
        var plans=Regex.Matches(session,@"(?m)^\d+ keymap ([A-Za-z0-9_-]{1,48}) (.*)$")
            .Cast<Match>().GroupBy(m=>m.Groups[1].Value);
        foreach(var group in plans){
            string owner=group.Key;
            if(group.Count()!=1 || !Enabled(owner) || !NoDescriptor(owner) || Rows.Any(r=>r.Source==owner) ||
               observed.ContainsKey(owner) || Regex.Matches(session,@"(?m)^\d+ start "+owner+@"\r?$").Count!=1 ||
               Regex.Matches(session,@"(?m)^\d+ observe "+owner+@"\r?$").Count!=1 ||
               Regex.IsMatch(session,@"(?m)^\d+ stop "+owner+@"\r?$"))continue;
            var plan=Regex.Match(group.Single().Groups[2].Value,@"^([A-F0-9]{64}) ([A-F0-9]{64}) (\d+_\d+)\r?$");
            if(!plan.Success)continue;
            string entry=plan.Groups[1].Value,pak=plan.Groups[2].Value,nonce=plan.Groups[3].Value;
            if(Hash(Path.Combine(Mods,owner,@"Scripts\main.lua"))!=entry ||
               Hash(Path.Combine(Game,@"Pal\Content\Paks\LogicMods",owner+".pak"))!=pak)continue;
            // A settings change can invalidate an earlier sync in the same world.
            var receipt=Regex.Matches(log,@"(?m)^(?:\[[^\r\n\]]+\] )?\[Lua\] \[PalKeyManager\] keymap "+owner+@" (.*)$")
                .Cast<Match>().LastOrDefault();
            if(receipt==null)continue;
            var fields=receipt.Groups[1].Value.TrimEnd('\r').Split(' ');
            if(fields.Length<3 || fields.Length>66 || fields[0]!=nonce ||
               fields[1]!=(fields.Length-2).ToString(CultureInfo.InvariantCulture))continue;
            var ids=new HashSet<string>();
            var bases=new HashSet<string>();
            var assigned=new HashSet<string>();
            var actions=new List<string[]>();
            foreach(string field in fields.Skip(2)){
                var row=field.Split(',');
                if(row.Length!=4 || !Regex.IsMatch(row[0],@"^Map_[A-Za-z_][A-Za-z0-9_]{0,43}$") ||
                   !Regex.IsMatch(row[1],@"^[A-Za-z_][A-Za-z0-9_]{0,43}$") || !ids.Add(row[0]) ||
                   Chord.Normalize(row[2])!=row[2] || !bases.Add(row[2]) ||
                   (row[3]!="OFF" && (Chord.Normalize(row[3])!=row[3] || row[3].Split('+').Last()=="ESCAPE" ||
                                      !assigned.Add(row[3]))))break;
                actions.Add(row);
            }
            if(actions.Count!=fields.Length-2)continue;
            string hash=Settings.BindingHash(entry,pak);
            foreach(var row in actions){
                Supported(owner,hash,row[0],row[1],row[2],true,observedCall:row[3],actionMap:true);
                if(!Rows.Last().Stale)Rows.Last().Reason=T("按模组动作表匹配，原模组提示可能显示原键。","Matched by action. The mod may display the original key.");
            }
        }
    }
    void AddRoutes(Dictionary<string,List<string>> signatures) {
        var routes=Regex.Matches(session,@"(?m)^\d+ route ((?:DLL|Bin|BP)-[A-Za-z0-9_-]+) (.*)$")
            .Cast<Match>().GroupBy(m=>m.Groups[1].Value);
        foreach(var group in routes){
            var owner=group.Key;
            if(owner.Length>48 || Rows.Any(r=>r.Source==owner) || group.Count()>128 ||
               Regex.IsMatch(session,@"(?m)^\d+ start "+owner+@"\r?$"))continue;
            bool bp=owner.StartsWith("BP-",StringComparison.Ordinal);
            string name=owner.Substring(owner.IndexOf('-')+1);
            string file=bp?Path.Combine(Game,@"Pal\Content\Paks\LogicMods",name+".pak"):
                owner.StartsWith("Bin-",StringComparison.Ordinal)?Path.Combine(Game,@"Pal\Binaries\Win64",name+".dll"):
                Path.Combine(Mods,name,@"dlls\main.dll");
            if(signatures.TryGetValue(owner,out var kinds) && (bp || kinds.Any(k=>!Regex.IsMatch(k,@":[02]$"))))continue;
            string hash=Hash(file);
            if(hash.Length!=64)continue;
            var actions=new Dictionary<string,string[]>();
            var remaining=observed.TryGetValue(owner,out var keys)?new List<string>(keys):new List<string>();
            foreach(var m in group){
                var f=m.Groups[2].Value.TrimEnd('\r').Split(' ');
                if(f.Length!=5 || f[0]!=hash || actions.ContainsKey(f[1]) ||
                   !Regex.IsMatch(f[1],bp?@"^BPKey_[A-F0-9]{32}$":@"^Cpp_[0-9]{1,10}$") ||
                   Chord.Normalize(f[2])!=f[2] || (f[3]!="OFF" && Chord.Normalize(f[3])!=f[3]))break;
                if(bp){
                    if(!Regex.IsMatch(f[4],@"^[A-Za-z0-9_]{1,192}$") || f[2].Contains("+") || f[3].Contains("+") || f[3]=="OFF")break;
                }else if(f[4]!="-" || (f[3]!="OFF" && !remaining.Remove(f[3])))break;
                actions.Add(f[1],f);
            }
            if(actions.Count!=group.Count() || remaining.Count!=0)continue;
            foreach(var f in actions.Values){
                string label=bp?f[4]:T("原生回调 ","Native callback ")+f[1].Substring(4);
                Supported(owner,hash,f[1],label,f[2],true,observedCall:f[3]);
                var row=Rows.Last();
                if(bp && !row.Stale){
                    row.Reason=T("已观察到蓝图按键委托，游戏响应未确认","Blueprint delegate observed. Gameplay response unverified");
                    if(row.Phase==Phase.Active)row.Phase=Phase.Unconfirmed;
                }
            }
        }
    }
    // Pal Insight also registers navigation, mouse and extended-key listeners.
    // They stay read-only. Never attribute an unexpected extra binding to them.
    internal static bool InsightListeners(List<string> remaining) {
        var allowed=new HashSet<string>{
            "LEFT_ARROW","RIGHT_ARROW","UP_ARROW","DOWN_ARROW","ESCAPE","TAB","SHIFT+TAB",
            "RETURN","SPACE","LEFT_MOUSE_BUTTON","W","A","S","D","E","Q"
        };
        for(int i=13;i<=24;i++)allowed.Add("F"+i);
        return remaining.All(key=>allowed.Remove(key));
    }
    void AddSites(Dictionary<string,List<string>> signatures) {
        var plans=Regex.Matches(session,@"(?m)^\d+ (?:sites|runtime|modules) ([A-Za-z0-9_-]{1,48}) (.*)$")
            .Cast<Match>().GroupBy(m=>m.Groups[1].Value).OrderBy(g=>g.Key,StringComparer.Ordinal);
        foreach(var group in plans){
            string owner=group.Key;
            if(group.Count()!=1 || !Enabled(owner) || !NoDescriptor(owner) || Rows.Any(r=>r.Source==owner) ||
               new[]{Panel,Ring,AutoPick,"PalboxAnywhere","PalKeyManager","PKMProbeA",Override.LabelSource,"ImmersivePalworld"}
                   .Contains(owner,StringComparer.OrdinalIgnoreCase) ||
               Regex.Matches(session,@"(?m)^\d+ start "+owner+@"\r?$").Count!=1 ||
               Regex.Matches(session,@"(?m)^\d+ observe "+owner+@"\r?$").Count!=1 ||
               Regex.IsMatch(session,@"(?m)^\d+ (stop|direct) "+owner+@"( |\r?$)") ||
               (signatures.TryGetValue(owner,out var kinds) && kinds.Any(s=>!s.EndsWith(":1",StringComparison.Ordinal))))continue;
            string[] fields=group.Single().Groups[2].Value.TrimEnd('\r').Split(' ');
            if(fields.Length<4 || fields.Length>67 || !Regex.IsMatch(fields[0],@"^[A-F0-9]{64}$") ||
               !Regex.IsMatch(fields[1],@"^(?:-|[A-F0-9]{64})$") || !Regex.IsMatch(fields[2],@"^[0-9]+_[0-9]+$"))continue;
            string scripts=Path.Combine(Mods,owner,"Scripts");
            bool modules=Regex.IsMatch(group.Single().Value,@"^\d+ modules ");
            if(Hash(Path.Combine(scripts,"main.lua"))!=fields[0] || SiteSettings(scripts,modules)!=fields[1])continue;
            var records=Regex.Matches(log,@"(?m)^(?:\[[^\r\n\]]+\] )?\[Lua\] \[PalKeyManager\] site "+owner+@"/(.*)$");
            bool runtime=modules || Regex.IsMatch(group.Single().Value,@"^\d+ runtime ");
            if(records.Count<1 || records.Count>64)continue;
            var registered=fields.Skip(3).Where(s=>!s.StartsWith("Poll_",StringComparison.Ordinal)).ToArray();
            int nextRegistration=0;
            var remaining=observed.TryGetValue(owner,out var seen)?new List<string>(seen):new List<string>();
            var actions=new List<(string id,string label,string original,string actual)>();
            var lines=new HashSet<string>();
            bool late=fields[3].StartsWith("Late_",StringComparison.Ordinal);
            for(int i=0;i<records.Count;i++){
                string[] record=records[i].Groups[1].Value.TrimEnd('\r').Split(' ');
                if(record.Length!=5 || record[4]!=fields[2] || actions.Any(a=>a.id==record[0]) ||
                   !int.TryParse(record[1],NumberStyles.None,CultureInfo.InvariantCulture,out int vk) ||
                   !int.TryParse(record[2],NumberStyles.None,CultureInfo.InvariantCulture,out int mask) || (mask&~0x70000)!=0)break;
                string original=Chord.From(vk,mask),actual=record[3]=="="?original:record[3];
                bool poll=record[0].StartsWith("Poll_",StringComparison.Ordinal);
                if(Chord.Normalize(original)!=original || (actual!="OFF" && Chord.Normalize(actual)!=actual) ||
                   (poll ? mask!=0 || actual.Contains("+") : actual!="OFF" && !remaining.Remove(actual)))break;
                if(runtime || poll){
                    var key=Regex.Match(record[0],poll?@"^Poll_([1-9][0-9]{0,5})$":@"^Dyn_([1-9][0-9]{0,5})_([A-Za-z_][A-Za-z_0-9]*)$");
                    string index=key.Groups[1].Value;
                    if(!key.Success || record[0].Length>48 ||
                       fields.Skip(3).Count(v=>v==(poll?"Poll_":"Dyn_")+index+"="+index)!=1)break;
                    string dynamicLabel=key.Groups[2].Value;
                    if(modules){
                        if(poll || !Regex.IsMatch(dynamicLabel,@"^M\d+_L\d+_C\d+_L\d+(?:_\w+)?$"))break;
                        dynamicLabel=T("快捷键 ","Shortcut ")+original;
                    }else if(poll)dynamicLabel=T("轮询按键（第 "+index+" 行）","Polled key (line "+index+")");
                    actions.Add((record[0],dynamicLabel,original,actual));
                    continue;
                }
                if(nextRegistration>=registered.Length)break;
                var spec=Regex.Match(registered[nextRegistration++],@"^(Call_[A-Za-z_][A-Za-z0-9_]{0,39}|(?:Inline|Late)_[A-F0-9]{32})=([1-9]\d{0,5})(?:,([A-Za-z_][A-Za-z0-9_]{0,39}))?$");
                if(!spec.Success || spec.Groups[1].Value!=record[0] || !lines.Add(spec.Groups[2].Value) ||
                   record[0].StartsWith("Late_",StringComparison.Ordinal)!=late)break;
                string line=spec.Groups[2].Value;
                string label=record[0].StartsWith("Call_",StringComparison.Ordinal)?record[0].Substring(5):
                    spec.Groups[3].Success?spec.Groups[3].Value:
                    T("脚本热键（第 "+line+" 行）","Script hotkey (line "+line+")");
                if(owner=="BPModLoaderMod" && fields[0]=="40D02E6CA9441913B6BE5F3C9B78C10AF5769BA62F35D77F76E8C1E56E77EBD7" &&
                   record[0]=="Inline_FB8B054D09224B30FD943D28546BFD23" && original=="INS")
                    label=T("重新加载蓝图模组","Reload blueprint mods");
                if(owner=="SmartPause" && fields[0]=="3023F329C1962A121F3A5739AB9FB21293365CFA34CC53BF6F9E389A95713B52"){
                    if(line=="2222" && original=="ESCAPE")label=T("退出菜单时解除暂停","Resume on menu exit");
                    if(line=="2225" && original=="M")label=T("关闭地图时解除暂停","Resume on map close");
                    if(line=="2228" && original=="B")label=T("关闭建造菜单时解除暂停","Resume on build menu close");
                }
                actions.Add((record[0],label,original,actual));
            }
            if(actions.Count!=records.Count || (!runtime && nextRegistration!=registered.Length))continue;
            if(remaining.Count!=0 && !(runtime && owner=="PalInsight" &&
                fields[0]=="398B3853C16902DF80A7C0762343BFD9004C85485DCD278E1B10766B9A2F3CBE" &&
                InsightListeners(remaining)))continue;
            string hash=Settings.BindingHash(fields[0],fields[1]);
            foreach(var action in actions){
                Supported(owner,hash,action.id,action.label,action.original,true,observedCall:action.actual);
                var row=Rows.Last();
                if(row.Simple){
                    row.Poll=true;
                    if(!row.Stale)row.Reason=T("只替换此模组查询的单键。修饰键可能被忽略。","Single-key query in this mod. Modifiers may be ignored.");
                }else if(row.Stale && action.actual!="OFF")observed[owner].Remove(action.actual);
                if(late && !row.Poll && row.Phase!=Phase.Invalid)
                    row.Reason=T("初始化时注册，只改模组响应，不改变游戏操作。","Registered during initialization. Changes the mod response only.");
            }
        }
    }
    string PreviousRequest(string action,string original){
        var found=Regex.Matches(log,@"\[PalKeyManager\] "+Regex.Escape(action)+" "+Regex.Escape(original)+@" -> ([A-Z0-9_+]+) requested");
        if(found.Count>1)return null;
        return found.Count==1?found[0].Groups[1].Value:original;
    }
    void Supported(string src,string hash,string id,string name,string key,bool matched,bool direct=false,string observedCall=null,bool actionMap=false) {
        var row=new Row{Source=src,Hash=hash,Id=id,Name=name,Original=key,Target="=",Editable=matched && Compatible && ManagerEnabled,ActionMap=actionMap};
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
        bool started=OnlineSnapshot && (observedCall!=null || Regex.IsMatch(session,@"(?m)^\d+ start "+Regex.Escape(src)+@"\r?$"));
        if(!started) {
            row.Phase=current && row.Target!="="?Phase.Pending:Phase.Unconfirmed;
            return;
        }
        // A click stages a future value. Reconcile the previous launch against its own snapshot.
        string previous=observedCall??PreviousRequest(direct?src+"/"+id:id,key);
        bool same=Regex.IsMatch(session,@"(?m)^\d+ config "+Regex.Escape(Config.Checksum)+@"\r?$");
        if(previous==null){row.Phase=Phase.Unconfirmed;return;}
        if(previous=="OFF" || ((actionMap || row.Simple) && observedCall!=null) || (observed.TryGetValue(src,out var keys) && keys.Remove(previous))) row.Actual=previous;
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
    bool NoDescriptor(string source) {
        string file=Path.Combine(Root,"adapters",source+".pkma");
        if(!Settings.PathChainSafe(Mods,file))return false;
        try { File.GetAttributes(file); return false; }
        catch(FileNotFoundException) { return true; }
        catch(DirectoryNotFoundException) { return true; }
        catch(IOException) { return false; }
        catch(UnauthorizedAccessException) { return false; }
    }
    void AddAdapters() {
        var dir=Path.Combine(Root,"adapters");
        if(!Directory.Exists(dir))return;
        string[] files;
        try { files=Directory.GetFiles(dir,"*.pkma"); }
        catch(Exception) { return; }
        foreach(var file in files){
            var d=Regex.Split(Read(file,512).Trim(),@"\s+");
            if(d.Length!=4 || d[0]!="FirstNamedBindV1" || !Regex.IsMatch(d[1],"^[A-Za-z0-9_]{1,48}$") ||
                d[1]!=Path.GetFileNameWithoutExtension(file) || !Regex.IsMatch(d[3],"^[A-Za-z0-9_]{1,48}$") ||
                !Regex.IsMatch(d[2],"^[0-9A-F]{64}$") || !Enabled(d[1]) || d[1]==Panel || d[1]==Ring ||
                d[1]=="PKMProbeA" || d[1].Equals(AutoPick,StringComparison.OrdinalIgnoreCase))continue;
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
        bool mapped=Rows.Any(r=>r.Source=="PalSquadAllOut" && r.ActionMap);
        foreach(var id in new[]{"ToggleHud","ToggleSettings","ToggleSelected","Slot1","Slot2","Slot3","Slot4","Slot5","DeployAll","RecallAll","Regroup","Emergency","ControllerMenuChord"}){
            if(mapped && id!="ControllerMenuChord")continue;
            if(id=="ControllerMenuChord" && Prop(ini,"EnableControllerMenu")!="true") continue;
            if(id.StartsWith("Slot") && (Prop(ini,"EnablePlainHotkeys")!="true" || Prop(ini,"RequireSlotPrefix")!="false"))continue;
            string key=Prop(ini,id);
            if(key=="")continue;
            if(Regex.IsMatch(key,"^NumPad[0-9]$"))key=Chord.Keys[96+int.Parse(key.Substring(6))];
            if(id!="ControllerMenuChord")key=Chord.Normalize(key)??key;
            Only("Pal Squad: All Out!",id,key,reason,id=="ControllerMenuChord");
        }
    }
    public void Conflicts(){
        foreach(var a in Rows){a.Risks.Clear();a.Risks.AddRange(Rows.Where(b=>Row.Overlap(a,b)));}
    }
    public void ValidateMaps(IEnumerable<Override> items){
        var targets=items.Where(x=>x.Id.StartsWith("Map_",StringComparison.Ordinal)).ToDictionary(x=>x.Identity);
        var occupied=new HashSet<string>();
        foreach(var row in Rows.Where(r=>r.ActionMap && !r.Stale)){
            string key=targets.TryGetValue(row.Identity,out var value) && value.Target!="="?value.Target:row.Original;
            if(key=="OFF")continue;
            if(key.Split('+').Last()=="ESCAPE" || !occupied.Add(row.Source+"/"+key))
                throw new InvalidDataException(T("同一动作表请使用不同按键，并保留 Esc。","Choose distinct keys within each action map and reserve Esc."));
        }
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
        ValidateMaps(items);
        Config.Save(items);
    }
}
}
