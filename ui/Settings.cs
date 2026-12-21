using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text;
using System.Text.RegularExpressions;
using System.Security.Cryptography;
using System.Windows.Input;

namespace PKM {
internal static class Chord {
    public static readonly Dictionary<int,string> Keys = Build();
    static Dictionary<int,string> Build() {
        var map = new Dictionary<int,string> {
            {1,"LEFT_MOUSE_BUTTON"},{2,"RIGHT_MOUSE_BUTTON"},{4,"MIDDLE_MOUSE_BUTTON"},
            {5,"XBUTTON_ONE"},{6,"XBUTTON_TWO"},
            {8,"BACKSPACE"},{9,"TAB"},{13,"RETURN"},{27,"ESCAPE"},{32,"SPACE"},
            {33,"PAGE_UP"},{34,"PAGE_DOWN"},{35,"END"},{36,"HOME"},{37,"LEFT_ARROW"},
            {38,"UP_ARROW"},{39,"RIGHT_ARROW"},{40,"DOWN_ARROW"},{45,"INS"},{46,"DEL"},
            {106,"MULTIPLY"},{107,"ADD"},{109,"SUBTRACT"},{110,"DECIMAL"},{111,"DIVIDE"}
        };
        string[] digits = "ZERO ONE TWO THREE FOUR FIVE SIX SEVEN EIGHT NINE".Split(' ');
        for(int i=0;i<10;i++) {map[48+i]=digits[i]; map[96+i]="NUM_"+digits[i];}
        for(int i=65;i<=90;i++) map[i]=((char)i).ToString();
        for(int i=1;i<=24;i++) map[i+111]="F"+i;
        return map;
    }
    public static string Normalize(string value) {
        if (string.IsNullOrWhiteSpace(value)) return null;
        var parts=value.ToUpperInvariant().Replace("CTRL+","CONTROL+").Split('+');
        string key=parts.Last();
        if(!Keys.ContainsValue(key)) return null;
        string[] mods={"CONTROL","ALT","SHIFT"};
        var ordered=mods.Where(parts.Contains).ToList();
        if(ordered.Count!=parts.Length-1) return null;
        ordered.Add(key);
        return string.Join("+",ordered);
    }
    public static string From(int vk,int mask) {
        if(!Keys.TryGetValue(vk,out string key)) key="VK_"+vk;
        return ((mask&131072)!=0?"CONTROL+":"")+((mask&262144)!=0?"ALT+":"")+((mask&65536)!=0?"SHIFT+":"")+key;
    }
    public static string Display(string text) {
        if(string.IsNullOrEmpty(text)) return "—";
        string[] values=text.Split('+');
        string key=values.Last();
        int vk=Keys.FirstOrDefault(p=>p.Value==key).Key;
        if(vk>=48 && vk<=57) key=(vk-48).ToString();
        if(vk>=96 && vk<=105) key="Num "+(vk-96);
        switch(vk){
            case 106:key="Num *";break;
            case 107:key="Num +";break;
            case 109:key="Num -";break;
            case 110:key="Num .";break;
            case 111:key="Num /";break;
        }
        if(vk>=1 && vk<=6) key="Mouse "+(vk==4?3:vk>4?vk-1:vk);
        if(key.EndsWith("_ARROW")) key=key.Split('_')[0];
        values[values.Length-1]=key;
        return string.Join(" + ",values).Replace("CONTROL","Ctrl").Replace("SHIFT","Shift").Replace("ALT","Alt");
    }
    public static string Capture(KeyEventArgs e) {
        var key=e.Key==Key.System?e.SystemKey:e.Key;
        int vk=KeyInterop.VirtualKeyFromKey(key);
        if(vk<8 || !Keys.ContainsKey(vk) || (Keyboard.Modifiers&ModifierKeys.Windows)!=0) return null;
        int mask=0;
        if(Keyboard.Modifiers.HasFlag(ModifierKeys.Shift)) mask|=65536;
        if(Keyboard.Modifiers.HasFlag(ModifierKeys.Control)) mask|=131072;
        if(Keyboard.Modifiers.HasFlag(ModifierKeys.Alt)) mask|=262144;
        return From(vk,mask);
    }
}
internal class Override {
    public string Source,Hash,Id,Original,Target,Alias="";
    public const string LabelSource="PKM_ObservedLabel";
    public bool Observation;
    string StoredSource=>Observation?LabelSource:Source;
    public string Identity => StoredSource+"/"+Id+"/Keyboard/Global/Primary";
    public string Encode() {
        var alias=Alias.Length==0?"-":Settings.Hex(Settings.Utf8.GetBytes(Alias));
        return string.Join(" ",StoredSource,Hash,Id,Observation?"OBSERVED":Original,Target,alias);
    }
}
internal sealed class Settings {
    public readonly Dictionary<string,Override> Values = new Dictionary<string,Override>();
    internal static readonly UTF8Encoding Utf8 = new UTF8Encoding(false,true);
    internal static string Hex(byte[] bytes)=>BitConverter.ToString(bytes).Replace("-","");
    internal static string Digest(byte[] bytes) {using(var h=SHA256.Create()) return Hex(h.ComputeHash(bytes));}
    internal static string BindingHash(string first,string second)=>Digest(Utf8.GetBytes(first+":"+second));
    internal static bool IsReparsePoint(string path) {
        try { return (File.GetAttributes(path)&FileAttributes.ReparsePoint)!=0; }
        catch(Exception) { return false; }
    }
    // Reject a reparse point at every existing component from anchor down to path
    // and reject any lexical escape outside anchor.
    internal static bool PathChainSafe(string anchor,string path) {
        try {
            if(string.IsNullOrEmpty(anchor) || string.IsNullOrEmpty(path)) return false;
            string a=Path.GetFullPath(anchor).TrimEnd('\\','/');
            string t=Path.GetFullPath(path).TrimEnd('\\','/');
            if(!t.Equals(a,StringComparison.OrdinalIgnoreCase) &&
               !t.StartsWith(a+Path.DirectorySeparatorChar,StringComparison.OrdinalIgnoreCase)) return false;
            if(!Directory.Exists(a) && !File.Exists(a)) return false;
            if(IsReparsePoint(a)) return false;
            if(t.Equals(a,StringComparison.OrdinalIgnoreCase)) return true;
            string rel=t.Substring(a.Length+1);
            string cur=a;
            foreach(string part in rel.Split(new[]{'\\','/'},StringSplitOptions.RemoveEmptyEntries)) {
                if(part=="." || part=="..") return false;
                cur=Path.Combine(cur,part);
                if(Directory.Exists(cur) || File.Exists(cur)) {
                    if(IsReparsePoint(cur)) return false;
                } else break;
            }
            return true;
        } catch(Exception) { return false; }
    }
    internal static string TryFingerprint(string path,string anchor) {
        if(anchor!=null && !PathChainSafe(anchor,path)) return "";
        try { return Fingerprint(path); }
        catch(IOException){ return ""; }
        catch(UnauthorizedAccessException){ return ""; }
    }
    internal static string Fingerprint(string path) {
        if(!File.Exists(path)) return "";
        using(var h=SHA256.Create()) using(var f=File.OpenRead(path)) return Hex(h.ComputeHash(f));
    }
    readonly string path;
    string version;
    public string Checksum="inherit";
    public bool Invalid;
    public Settings(string directory) {
        path=Path.Combine(directory,"overrides.pkm");
        version=Fingerprint(path);
        if(version=="")return;
        try {
            if(new FileInfo(path).Length>32768) throw new InvalidDataException();
            Parse(File.ReadAllBytes(path));
        } catch(Exception ex) when (ex is InvalidDataException || ex is FormatException || ex is ArgumentException) {
            Invalid=true; Checksum="invalid"; Values.Clear();
        }
    }
    void Parse(byte[] input) {
        string text=Utf8.GetString(input);
        if(text.Length<70 || text[64]!='\n' || !text.EndsWith("\n",StringComparison.Ordinal)) throw new InvalidDataException();
        // Consume exactly the final LF. Any additional blank line is a bad record at startup.
        string[] lines=text.Substring(65,text.Length-66).Split('\n');
        Checksum=Digest(input.Skip(65).ToArray());
        if(Checksum!=text.Substring(0,64)) throw new InvalidDataException();
        bool legacy=lines[0]=="PKM1";
        if((!legacy && lines[0]!="PKM2") || (legacy && lines.Length<4))throw new InvalidDataException();
        foreach(string line in lines.Skip(legacy?3:1)) {
            var v=(legacy?lines[1]+" "+lines[2]+" "+line+" -":line).Split(' ');
            if(v.Length!=6 || !Regex.IsMatch(v[0],"^[A-Za-z0-9_-]{1,48}$") || !Regex.IsMatch(v[2],"^[A-Za-z0-9_]{1,48}$")
              || !Regex.IsMatch(v[1],"^[0-9A-F]{64}$") || (v[0]==Override.LabelSource ? v[3]!="OBSERVED" || v[4]!="=" : Chord.Normalize(v[3])!=v[3]) ||
              (v[4]!="OFF" && v[4]!="=" && Chord.Normalize(v[4])!=v[4]) || v[4]==v[3]) throw new InvalidDataException();
            var item=new Override{Source=v[0],Hash=v[1],Id=v[2],Original=v[3],Target=v[4]};
            if(v[5]!="-") {
                if(!Regex.IsMatch(v[5],"^([0-9A-F]{2}){1,192}$")) throw new InvalidDataException();
                item.Alias=Utf8.GetString(Enumerable.Range(0,v[5].Length/2).Select(i=>Convert.ToByte(v[5].Substring(i*2,2),16)).ToArray());
                if(item.Alias.Length>48 || item.Alias.Any(char.IsControl)) throw new InvalidDataException();
            }
            Values.Add(item.Identity,item);
        }
    }
    public void Save(IEnumerable<Override> items) {
        var rows=items.OrderBy(i=>i.Identity,StringComparer.Ordinal).Select(i=>i.Encode()+"\n");
        string body="PKM2\n"+string.Concat(rows);
        var bytes=Utf8.GetBytes(Digest(Utf8.GetBytes(body))+"\n"+body);
        if(bytes.Length>32768) throw new InvalidDataException("32 KiB");
        var check=new Settings(Path.GetDirectoryName(path));
        check.Values.Clear();check.Parse(bytes);
        if(check.version!=version) throw new IOException("File changed / 文件已变化，请刷新");
        if(File.Exists(path) && (File.GetAttributes(path)&FileAttributes.ReparsePoint)!=0) throw new IOException("Linked path");
        string temp=path+"."+Guid.NewGuid().ToString("N")+".tmp";
        try {
            using(var stream=new FileStream(temp,FileMode.CreateNew,FileAccess.Write,FileShare.None)) {
                stream.Write(bytes,0,bytes.Length);stream.Flush(true);
            }
            if(Fingerprint(path)!=version)throw new IOException("Concurrent update / 文件已变化");
            if(version=="") File.Move(temp,path);
            else File.Replace(temp,path,Invalid?path+"."+Guid.NewGuid().ToString("N")+".bad":null);
            version=Digest(bytes); Checksum=check.Checksum; Invalid=false;
            Values.Clear();
            foreach(var pair in check.Values) Values.Add(pair.Key,pair.Value);
        } finally {if(File.Exists(temp))File.Delete(temp);}
    }
}
}
