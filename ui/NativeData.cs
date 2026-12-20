using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;

namespace PKM {
// Snapshot interchange for the in-game page. No UI or settings writes on export.
// The revision guards an edit against the entire observed catalog, not only its row.
internal static class NativeData {
    static string Field(string text){
        return (text??"").Replace('\r',' ').Replace('\n',' ').Replace('\t',' ').Replace('\0',' ');
    }
    static string Mode(Catalog model,Row row){
        if(model.Config.Invalid)return "view";
        if(row.Stale)return model.Config.Values.ContainsKey(row.Identity)?"reset":"view";
        if(row.Editable && (row.Actual=="" || row.Phase==Phase.Invalid))return "view";
        return row.Editable?"bind":row.Unknown?"label":"view";
    }
    internal static string Serialize(Catalog model){
        var body=new StringBuilder();
        foreach(var row in model.Rows){
            string[] fields={
                row.Source,row.Id,row.Hash,row.Pad?"GP":"KM",row.Name,row.Alias,
                row.Original,row.Actual,row.Target,Mode(model,row),row.Phase.ToString(),row.Reason,
                row.Risks.Count.ToString(CultureInfo.InvariantCulture)
            };
            body.Append(string.Join("\t",fields.Select(Field))).Append('\n');
        }
        string contents=model.Language+"\t"+model.Config.Checksum+"\t"+
            (model.OnlineSnapshot?"observed":"unconfirmed")+"\n"+body;
        return "PKMN1\t"+Settings.Digest(Settings.Utf8.GetBytes(contents))+"\t"+contents;
    }
    static string DecodeAlias(string encoded){
        if(encoded=="-")return "";
        if(!Regex.IsMatch(encoded,@"\A(?:[0-9A-F]{2}){1,192}\z"))return null;
        var bytes=Enumerable.Range(0,encoded.Length/2).Select(i=>Convert.ToByte(encoded.Substring(i*2,2),16)).ToArray();
        string alias=Settings.Utf8.GetString(bytes);
        return alias.Length<=48 && alias==alias.Trim() && !alias.Any(char.IsControl)?alias:null;
    }
    internal static int CommitRequest(Catalog model,byte[] data,string nonce,string digest){
        if(!model.ManagerEnabled || !model.Compatible)return 3;
        if(model.Config.Invalid || !Regex.IsMatch(nonce,@"\A[A-F0-9]{16}\z"))return 6;
        if(data==null || data.Length==0 || data.Length>65536 || Settings.Digest(data)!=digest || data[data.Length-1]!='\n')return 6;
        try{
            string[] lines=Settings.Utf8.GetString(data).Split('\n');
            string[] header=lines[0].Split('\t');
            if(lines.Length<3 || header.Length!=3 || header[0]!="PKMA1" || header[1]!=nonce ||
               !Regex.IsMatch(header[2],@"\A[A-F0-9]{64}\z"))return 6;
            if(header[2]!=Serialize(model).Split(new[]{'\t'},3)[1])return 5;
            // Copy the stored records, including absent sources and prior snapshot labels.
            var values=new Dictionary<string,Override>(model.Config.Values);
            var seen=new HashSet<string>();
            for(int i=1;i<lines.Length-1;i++){
                var fields=lines[i].Split('\t');
                if(fields.Length!=3 || !int.TryParse(fields[0],NumberStyles.None,CultureInfo.InvariantCulture,out int index) ||
                   index<1 || index>model.Rows.Count || fields[0]!=index.ToString(CultureInfo.InvariantCulture))return 6;
                var row=model.Rows[index-1];
                string mode=Mode(model,row),target=fields[1],alias=DecodeAlias(fields[2]);
                if(mode=="view" || (mode=="reset" && (target!="=" || alias!="")) || row.Pad || row.Id=="" || !seen.Add(row.Identity) || alias==null ||
                   (mode=="label" && target!="=") || (row.Simple && target.Contains("+")) || (row.Blueprint && target=="OFF") ||
                   (target!="=" && target!="OFF" &&
                   (target==row.Original || Chord.Normalize(target)!=target)) ||
                   (target==row.Target && alias==row.Alias))return 6;
                if(target=="=" && alias=="")values.Remove(row.Identity);
                else values[row.Identity]=new Override{Source=row.Source,Id=row.Id,Hash=row.Hash,Observation=row.Observation,
                    Original=row.Original,Target=target,Alias=alias};
            }
            // Save validates the full PKM2 file and checks the original fingerprint before atomic replacement.
            model.ValidateMaps(values.Values);
            model.Config.Save(values.Values);
            return 0;
        }catch(DecoderFallbackException){return 6;}
        catch(InvalidDataException){return 6;}
        catch(IOException){return 5;}
        catch(UnauthorizedAccessException){return 5;}
    }
    [DllImport("kernel32.dll")]
    static extern IntPtr GetStdHandle(int which);
    [DllImport("kernel32.dll")]
    static extern uint GetFileType(IntPtr handle);
    internal static int Pipe(string root,string local,string[] args){
        if((args.Length!=3 && args.Length!=5) || (args[2]!="zh-Hans" && args[2]!="en") ||
           GetFileType(GetStdHandle(-10))!=3 || GetFileType(GetStdHandle(-11))!=3 ||
           (File.GetAttributes(root)&FileAttributes.ReparsePoint)!=0)return 2;
        // The lab never consults the normal player profile.
        string game=Path.GetFullPath(Path.Combine(root,@"..\..\..\..\.."));
        if(File.Exists(Path.Combine(game,"pkm-lab-only")))local=Path.Combine(game,@"..\profile");
        var catalog=new Catalog(root,local,args[2]);
        if(!catalog.ManagerEnabled || !catalog.Compatible)return 3;
        if(args.Length==5){
            using(var input=Console.OpenStandardInput())
            using(var bytes=new MemoryStream()){
                byte[] chunk=new byte[4096];
                int n;
                while((n=input.Read(chunk,0,chunk.Length))>0){
                    if(bytes.Length+n>65536)return 6;
                    bytes.Write(chunk,0,n);
                }
                int result=CommitRequest(catalog,bytes.ToArray(),args[3],args[4]);
                if(result!=0)return result;
            }
        }
        try{
            if(args.Length==5)catalog=new Catalog(root,local,args[2]);
            byte[] data=Settings.Utf8.GetBytes(Serialize(catalog));
            using(var output=Console.OpenStandardOutput())output.Write(data,0,data.Length);
            return 0;
        }catch(Exception){return 7;}
    }
    internal static int Export(string root,string local,string language){
        if(language!="zh-Hans" && language!="en")return 2;
        try { if((File.GetAttributes(root)&FileAttributes.ReparsePoint)!=0)return 2; }
        catch(Exception){return 2;}
        var catalog=new Catalog(root,local,language);
        if(!catalog.ManagerEnabled || !catalog.Compatible)return 3;
        string data=Serialize(catalog);
        var dest=Path.Combine(root,"native.tsv");
        string temp=dest+"."+Guid.NewGuid().ToString("N")+".tmp";
        try{
            File.WriteAllText(temp,data,Settings.Utf8);
            if(!File.Exists(dest))File.Move(temp,dest);
            else{
                if((File.GetAttributes(dest)&FileAttributes.ReparsePoint)!=0)return 4;
                File.Replace(temp,dest,null);
            }
            return 0;
        }finally{if(File.Exists(temp))File.Delete(temp);}
    }
}
}
