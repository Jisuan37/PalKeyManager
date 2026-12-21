using System;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Imaging;
namespace PKM {
internal static class Tests {
    static void Click(Shell shell,string button) {
        var b=shell.Control<Button>(button);
        Assert(b.IsEnabled,button+" is disabled");
        b.RaiseEvent(new RoutedEventArgs(Button.ClickEvent,b));
    }
    static void Exercise(Shell shell) {
        Row Panel()=>shell.Data.Rows.Single(r=>r.Id=="TogglePanel");
        var path=Path.Combine(shell.Data.Root,"overrides.pkm");
        var host=Path.GetFullPath(Path.Combine(shell.Data.Root,@"..\..\..\..\.."));
        Assert(host.EndsWith(@"\work\lab\game") && File.Exists(Path.Combine(host,"pkm-lab-only")),"lab only");
        Assert(shell.Data.Rows.Count(r=>r.Phase==Phase.Active)==6,"six confirmed");
        Assert(Panel().Actual=="F14","mapped baseline");
        string before=Settings.Fingerprint(path);
        shell.Edit(Panel(),null);
        shell.Control<TextBox>("Alias").Text="不保存";
        Click(shell,"Dismiss");
        Assert(Panel().Alias=="" && before==Settings.Fingerprint(path),"cancel dialog");
        shell.Edit(Panel(),null);
        Click(shell,"Reset");
        Click(shell,"Cancel");
        Assert(Panel().Target=="F14" && before==Settings.Fingerprint(path),"undo all");
        shell.Edit(Panel(),null);
        shell.Control<TextBox>("Alias").Text="附近 · 仅测试";
        shell.Control<ComboBox>("Choice").SelectedItem="F15";
        Click(shell,"Confirm");
        Assert(Panel().Target=="F15" && Panel().Alias.Contains("附近"),"stage key");
        Assert(before==Settings.Fingerprint(path),"staging must not save");
        Click(shell,"Language");
        Assert(Panel().Target=="F15" && Panel().Alias.Contains("附近"),"switch language");
        Click(shell,"Apply");
        Assert(Panel().Phase==Phase.Pending && Panel().Actual=="F14" && Panel().Target=="F15","pending distinction");
        Assert(shell.Data.Rows.Count(r=>r.Phase==Phase.Active)==5,"unchanged rows active");
        Console.WriteLine("Editor apply, cancel, language, aliases, observed/pending OK");
    }
    static void Assert(bool condition,string label){
        if(!condition)throw new Exception(label);
    }
    static void Render(Shell shell,int width,int height,string path){
        var body=(FrameworkElement)shell.Window.Content;
        body.Measure(new Size(width,height));
        body.Arrange(new Rect(0,0,width,height));
        body.UpdateLayout();
        var bitmap=new RenderTargetBitmap(width,height,96,96,PixelFormats.Pbgra32);
        bitmap.Render(body);
        var encoder=new PngBitmapEncoder();
        encoder.Frames.Add(BitmapFrame.Create(bitmap));
        using(var file=File.Create(path))encoder.Save(file);
    }
    static void DirectLab(string[] args){
        string host=Path.GetFullPath(Path.Combine(args[0],@"..\..\..\..\.."));
        Assert(host.EndsWith(@"\work\lab\game") && File.Exists(Path.Combine(host,"pkm-lab-only")),"lab only");
        var shell=new Shell(args[0],args[1],"zh-Hans");
        var ui=shell.Data;
        var rows=ui.Rows.Where(x=>x.Source=="DirectSample").ToArray();
        foreach(var item in ui.Rows.Where(x=>x.Source.StartsWith("Direct")))
            Console.WriteLine(item.Source+" "+item.Name+" "+item.Original+" -> "+item.Actual+" "+item.Phase);
        Assert(rows.Length==4 && rows.All(r=>r.Editable),"all direct rows");
        var otherRows=ui.Rows.Where(r=>r.Source=="DirectOther").ToArray();
        Assert(otherRows.Length>=1 && otherRows.All(r=>r.Editable),"other source");
        var controls=ui.Rows.Where(r=>r.Source=="DirectConditional").ToList();
        Assert(controls.Count==2 && controls.All(r=>!r.Editable && r.Unknown),"conditional and delayed");
        Row flash=rows.Single(r=>r.Id=="Local_Flash"),pin=rows.Single(r=>r.Id=="Local_Pin");
        Row anon=rows.Single(r=>r.Original=="F15");
        Assert(anon.Name.StartsWith("未知按键 "),"anonymous label");
        switch(args[2]){
            case "box":
            case "boxcheck":
                var box=ui.Rows.Where(r=>r.Source=="PalboxAnywhere" && r.Editable).ToArray();
                Assert(box.Length==2,"box count");
                var open=box.Single(r=>r.Id=="Local_handle_open_key");
                var select=box.Single(r=>r.Id=="Local_handle_selector_key");
                Assert(open.Original=="K" && select.Original=="L","original box");
                if(args[2]=="boxcheck"){
                    Assert(open.Actual=="F19" && select.Actual=="F20","box snapshot");
                    return;
                }
                Assert(open.Actual=="K" && select.Actual=="L","box baseline");
                open.Target="F19";select.Target="F20";
                break;
            case "move":
                Assert(flash.Actual=="F13" && pin.Actual=="F13","baseline snapshot");
                shell.Edit(flash,null);
                shell.Control<ComboBox>("Choice").SelectedItem="F14";
                Click(shell,"Confirm"); Click(shell,"Cancel");
                Assert(flash.Target=="=","cancel");
                shell.Edit(flash,null);
                shell.Control<ComboBox>("Choice").SelectedItem="F14";
                Click(shell,"Confirm");
                Assert(flash.Target=="F14" && flash.Risks.Count==0,"stage");
                Click(shell,"Apply");
                Assert(shell.Data.Rows.Single(x=>x.Identity==flash.Identity).Phase==Phase.Pending,"pending");
                return;
            case "swap":
                Assert(flash.Actual=="F14" && flash.Phase==Phase.Active && pin.Actual=="F13","moved");
                flash.Target="F15";anon.Target="F13";anon.Alias="匿名测试";pin.Target="OFF";
                break;
            case "restore":
                Assert(flash.Actual=="F15" && pin.Actual=="OFF" && anon.Actual=="F13" && anon.Label=="匿名测试","swapped");
                flash.Target=anon.Target=pin.Target="=";anon.Alias="";
                break;
            case "verify":
                Assert(rows.All(r=>r.Original==r.Actual && r.Phase==Phase.Inherited),"restored");
                return;
            default:throw new InvalidDataException();
        }
        ui.Commit();ui.Commit();
    }
    static void NativeRequests(string root,string local){
        const string nonce="0123456789ABCDEF";
        string settings=Path.Combine(root,"overrides.pkm");
        string original=Settings.Fingerprint(settings);
        Catalog Fixture(){
            var model=new Catalog(root,local,"en"){Compatible=true};
            model.Rows.Add(new Row{Id="",Target="=",Original="K",Source="ReadOnly"});
            model.Rows.Add(new Row{Id="Button",Source="Example",Hash=Catalog.PanelHash,Original="F10",Target="=",Editable=true,Actual="F10",Phase=Phase.Inherited});
            return model;
        }
        var model=Fixture();
        string Header()=>"PKMA1\t"+nonce+"\t"+NativeData.Serialize(model).Split('\t')[1]+"\n";
        int Send(string raw,string digest=null){
            byte[] bytes=Settings.Utf8.GetBytes(raw);
            return NativeData.CommitRequest(model,bytes,nonce,digest??Settings.Digest(bytes));
        }
        string label=Settings.Hex(Settings.Utf8.GetBytes("面板"));
        string request=Header()+"1\t=\t"+label+"\n";
        Assert(Send(request,new string('0',64))==6,"native digest");
        Assert(Send(request.Replace(nonce,"1123456789ABCDEF"))==6,"native nonce");
        Assert(Send("PKMA1\t"+nonce+"\t"+new string('0',64)+"\n1\t=\t-\n")==5,"native stale catalog");
        foreach(string bad in new[]{"","1\t=\t-\r\n","1\t=\t-","1\t=\tFF\n","1\t=\t0A\n","1\t=\t6a\n",
            "1\t=\t"+new string('4',98)+"\n","1\t=\t-\n1\t=\t41\n","01\t=\t-\n","0\t=\t-\n","6\t=\t-\n",
            "1\tOFF\t-\n","1\tF11\t-\n","4\t=\t41\n","5\t=\t-\n","5\tCTRL+F11\t-\n","5\tF10\t-\n",
            "5\tBAD\t-\n","5\tOFF\t-\n2\t=\tC0AF\n",new string('x',65536)+"\n"})
            Assert(Send(Header()+bad)==6,"invalid native request");
        Assert(Settings.Fingerprint(settings)==original,"all rejected without writes");
        Assert(Send(request)==0,"alias-only apply");
        model=Fixture();
        Assert(model.Rows[0].Alias=="面板" && model.Rows[1].Alias=="昵称 F9","unrelated alias preserved");
        Assert(Send(request)==5,"no replay after save");
        Assert(Send(Header()+"1\t=\t"+label+"\n")==6,"unchanged alias");
        var concurrent=Fixture();
        Assert(Send(Header()+"1\t=\t-\n5\tCONTROL+F11\t"+label+"\n")==0,"native multi-row apply");
        var saved=new Settings(root);
        Assert(!saved.Values.ContainsKey(model.Rows[0].Identity) && saved.Values[model.Rows[1].Identity].Alias=="昵称 F9" &&
            saved.Values[model.Rows[4].Identity].Target=="CONTROL+F11" && saved.Values[model.Rows[4].Identity].Alias=="面板","native persistence");
        model=concurrent;
        Assert(Send(Header()+"2\t=\t-\n")==5 && new Settings(root).Checksum==saved.Checksum,"native concurrent change");
        Console.WriteLine("Native request validation and atomic save OK");
    }
    static void WriteTest(string path,string text){
        Directory.CreateDirectory(Path.GetDirectoryName(path));
        File.WriteAllText(path,text,new UTF8Encoding(false));
    }
    static void AutoPickCatalog(string package){
        string dir=Path.Combine(AppDomain.CurrentDomain.BaseDirectory,"autopick-"+Guid.NewGuid().ToString("N"));
        string ue=Path.Combine(dir,@"game\Mods\NativeMods\UE4SS");
        string root=Path.Combine(ue,@"Mods\PalKeyManager");
        string mods=Path.GetDirectoryName(root);
        string local=Path.Combine(dir,"profile");
        string scripts=Path.Combine(mods,"AutoPick2","Scripts");
        string main=Path.Combine(scripts,"main.lua"),cfg=Path.Combine(scripts,"config.lua");
        string fixture=Path.GetFullPath(Path.Combine(package,@"..\tests\Mods\AutoPick2\Scripts"));
        string snap=Path.Combine(root,"snapshot.tsv"),sess=Path.Combine(root,"session.log");
        string ueLog=Path.Combine(ue,"UE4SS.log");
        var now=DateTime.UtcNow;
        try{
            Directory.CreateDirectory(root);
            Directory.CreateDirectory(local);
            Directory.CreateDirectory(scripts);
            File.Copy(Path.Combine(fixture,"main.lua"),main,true);
            File.Copy(Path.Combine(fixture,"config.lua"),cfg,true);
            Assert(Settings.Fingerprint(main)==Catalog.AutoPickHash,"autopick fixture main");
            string cfgHash=Settings.Fingerprint(cfg);
            WriteTest(Path.Combine(root,"enabled.txt"),"");
            WriteTest(Path.Combine(root,"language.txt"),"en");
            WriteTest(Path.Combine(root,@"dlls\main.dll"),"dll");
            WriteTest(Path.Combine(mods,"mods.txt"),"PalKeyManager : 1\nAutoPick2 : 1\n");
            WriteTest(ueLog,"Mod 'PalKeyManager' has enabled.txt\n");
            string rows="vk\tmask\tkind\tsource\n76\t262144\t1\tAutoPick2\n";
            string baseline="1 config inherit\n1 start AutoPick2\n1 settings AutoPick2 "+cfgHash+
                "\n1 direct AutoPick2 "+Catalog.AutoPickHash+" ToggleAutoPick=ALT+L\n1 start PalKeyManager\n1 snapshot rows=1\n";
            Action<string,string,string> writeState=(sessText,snapText,ueText)=>{
                WriteTest(sess,sessText);WriteTest(snap,snapText);WriteTest(ueLog,ueText);
                File.SetLastWriteTimeUtc(Path.Combine(root,@"dlls\main.dll"),now.AddSeconds(-10));
                File.SetLastWriteTimeUtc(snap,now.AddSeconds(-5));
                File.SetLastWriteTimeUtc(sess,now.AddSeconds(-1));
            };
            writeState(baseline,rows,"Mod 'PalKeyManager' has enabled.txt\n");
            var model=new Catalog(root,local,"en",true);
            var row=model.Rows.Single(r=>r.Source==Catalog.AutoPick && r.Id=="ToggleAutoPick");
            Assert(row.Editable && row.Name=="Auto-pick toggle" && row.Original=="ALT+L" &&
                row.Actual=="ALT+L" && row.Phase==Phase.Inherited && row.Risks.Count==0,"autopick baseline row");
            Action<string,string,string> reject=(sText,snapText,ueText)=>{
                writeState(sText,snapText,ueText);
                var checkedModel=new Catalog(root,local,"en",true);
                var checkedRow=checkedModel.Rows.FirstOrDefault(r=>r.Source==Catalog.AutoPick && r.Id=="ToggleAutoPick");
                Assert(checkedRow==null || !checkedRow.Editable,"autopick unverified state editable");
                string serialized=NativeData.Serialize(checkedModel);
                var checkedLine=serialized.Split('\n').Skip(1).FirstOrDefault(line=>line.Length!=0 && line.Split('\t')[0]==Catalog.AutoPick);
                if(checkedLine!=null) Assert(checkedLine.Split('\t')[9]!="bind","autopick unverified state exported bind");
                if(checkedRow!=null) {
                    int checkedIndex=checkedModel.Rows.IndexOf(checkedRow)+1;
                    var requestBytes=Settings.Utf8.GetBytes("PKMA1\t0123456789ABCDEF\t"+
                        serialized.Split('\t')[1]+"\n"+checkedIndex.ToString(CultureInfo.InvariantCulture)+"\tF20\t-\n");
                    Assert(NativeData.CommitRequest(checkedModel,requestBytes,"0123456789ABCDEF",
                        Settings.Digest(requestBytes))==6,"autopick unverified state accepted native save");
                }
            };
            const string enabledLog="Mod 'PalKeyManager' has enabled.txt\n";
            string extended=rows+"119\t0\t1\tLateSource\n";
            string second=baseline+"2 snapshot rows=2 us=17\n";
            string replaced=extended.Replace("119\t","120\t");
            string third=second+"3 snapshot rows=2 us=9 sha256="+Settings.Digest(Settings.Utf8.GetBytes(replaced))+"\n";
            foreach(var state in new[]{
                (second,extended,"F8"),(third,replaced,"F9"),
                (third+"4 snapshot rows=1 us=12 sha256="+Settings.Digest(Settings.Utf8.GetBytes(rows))+"\n",rows,""),
                (baseline+"2 snapshot unavailable or truncated\n3 snapshot rows=1 us=11\n",rows,"")}) {
                writeState(state.Item1,state.Item2,enabledLog);
                var refreshed=new Catalog(root,local,"en",true);
                Assert(refreshed.OnlineSnapshot && refreshed.Rows.Any(r=>r.Source==Catalog.AutoPick && r.Editable) &&
                    (refreshed.Rows.SingleOrDefault(r=>r.Source=="LateSource")?.Actual??"")==state.Item3,
                    "latest snapshot publication after registration, replacement, removal or recovery");
            }
            reject(third,extended,enabledLog);
            reject(baseline+"2 config inherit\n3 snapshot rows=1\n",rows,enabledLog);
            reject(baseline+"2 start PalKeyManager\n3 snapshot rows=1\n",rows,enabledLog);
            reject(second,rows,enabledLog);
            reject(baseline+"2 snapshot unavailable\n",rows,enabledLog);
            reject(baseline+"2 snapshot unavailable or truncated\n",rows,enabledLog);
            reject(baseline+"2 snapshot rows=1 us=bad\n",rows,enabledLog);
            string descriptor=Path.Combine(root,"adapters","AutoPick2.pkma");
            WriteTest(descriptor,"FirstNamedBindV1 AutoPick2 "+Catalog.AutoPickHash+" ToggleAutoPick\n");
            reject("1 config inherit\n1 start AutoPick2\n1 start PalKeyManager\n1 snapshot rows=1\n",rows,enabledLog);
            reject(baseline,rows,enabledLog);
            File.Delete(descriptor);
            descriptor=Path.Combine(root,"adapters","autopick2.PKMA");
            WriteTest(descriptor,"FirstNamedBindV1 autopick2 "+Catalog.AutoPickHash+" ToggleAutoPick\n");
            reject(baseline,rows,enabledLog);
            File.Delete(descriptor);
            reject(baseline.Replace("ToggleAutoPick=ALT+L","Toggled=ALT+L"),rows,enabledLog);
            reject(baseline.Replace("settings AutoPick2 "+cfgHash,"settings AutoPick2 "+new string('0',64)),
                rows,"Mod 'PalKeyManager' has enabled.txt\n");
            reject("1 start x settings AutoPick2 "+cfgHash+"\n"+
                baseline.Replace("settings AutoPick2 "+cfgHash,"settings AutoPick2 "+new string('0',64)),
                rows,"Mod 'PalKeyManager' has enabled.txt\n");
            reject(baseline.Replace(Catalog.AutoPickHash,new string('0',64)),rows,"Mod 'PalKeyManager' has enabled.txt\n");
            reject(baseline.Replace("1 start PalKeyManager","1 direct AutoPick2 "+Catalog.AutoPickHash+
                " ToggleAutoPick=ALT+L\n1 start PalKeyManager"),rows,"Mod 'PalKeyManager' has enabled.txt\n");
            reject(baseline.Replace("1 start PalKeyManager","1 start AutoPick2\n1 start PalKeyManager"),
                rows,"Mod 'PalKeyManager' has enabled.txt\n");
            reject(baseline.Replace("ToggleAutoPick=ALT+L","ToggleAutoPick=ALT+L Extra=F1"),
                rows,"Mod 'PalKeyManager' has enabled.txt\n");
            reject(baseline,"vk\tmask\tkind\tsource\n75\t0\t1\tAutoPick2\n","Mod 'PalKeyManager' has enabled.txt\n");
            reject(baseline,rows+"76\t262144\t1\tAutoPick2\n","Mod 'PalKeyManager' has enabled.txt\n");
            reject(baseline,"vk\tmask\tkind\tsource\n76\t0\t1\tAutoPick2\n","Mod 'PalKeyManager' has enabled.txt\n");
            writeState(baseline,rows,"Mod 'PalKeyManager' has enabled.txt\n");
            // Contradictory settings rows, unknown kind/mask bits, extra rows,
            // invalid modifiers and config/plan disagreement must all fail closed.
            reject(baseline+"1 settings AutoPick2 "+new string('0',64)+"\n",rows,"Mod 'PalKeyManager' has enabled.txt\n");
            reject(baseline,"vk\tmask\tkind\tsource\n76\t262144\t0\tAutoPick2\n","Mod 'PalKeyManager' has enabled.txt\n");
            reject(baseline,"vk\tmask\tkind\tsource\n76\t262145\t1\tAutoPick2\n","Mod 'PalKeyManager' has enabled.txt\n");
            reject(baseline.Replace("snapshot rows=1","snapshot rows=2"),
                rows+"oops\t0\t1\tAutoPick2\n","Mod 'PalKeyManager' has enabled.txt\n");
            reject(baseline.Replace("ToggleAutoPick=ALT+L","ToggleAutoPick=ALT+K"),
                "vk\tmask\tkind\tsource\n75\t262144\t1\tAutoPick2\n","Mod 'PalKeyManager' has enabled.txt\n");
            string activeBinding=Settings.BindingHash(Catalog.AutoPickHash,cfgHash);
            writeState(third,replaced,enabledLog);
            var beforeSave=new Catalog(root,local,"en",true);
            int saveIndex=beforeSave.Rows.FindIndex(r=>r.Identity==row.Identity)+1;
            string revision=NativeData.Serialize(beforeSave).Split('\t')[1];
            var saveRequest=Settings.Utf8.GetBytes("PKMA1\t0123456789ABCDEF\t"+revision+"\n"+
                saveIndex.ToString(CultureInfo.InvariantCulture)+"\tF20\t"+Settings.Hex(Settings.Utf8.GetBytes("拾取"))+"\n");
            Assert(NativeData.CommitRequest(beforeSave,saveRequest,"0123456789ABCDEF",Settings.Digest(saveRequest))==0,
                "save AutoPick2 after late registration");
            var savedSettings=new Settings(root);
            var savedBinding=savedSettings.Values[row.Identity];
            Assert(savedBinding.Hash==activeBinding && savedBinding.Target=="F20" && savedBinding.Alias=="拾取",
                "AutoPick2 native save must bind the entry and configuration");
            string checksum=savedSettings.Checksum;
            string active=baseline.Replace("config inherit","config "+checksum);
            string activeRows="vk\tmask\tkind\tsource\n131\t0\t1\tAutoPick2\n";
            string request="Mod 'PalKeyManager' has enabled.txt\n[PalKeyManager] AutoPick2/ToggleAutoPick ALT+L -> F20 requested\n";
            writeState(active,activeRows,request);
            model=new Catalog(root,local,"en",true);
            row=model.Rows.Single(r=>r.Source==Catalog.AutoPick && r.Id=="ToggleAutoPick");
            Assert(row.Editable && row.Target=="F20" && row.Actual=="F20" && row.Alias=="拾取" &&
                row.Phase==Phase.Active,"autopick active row");
            writeState(active+"2 snapshot rows=2 us=17\n",activeRows+"119\t0\t1\tLateSource\n",request);
            var refreshedActive=new Catalog(root,local,"en",true).Rows.Single(r=>r.Identity==row.Identity);
            Assert(refreshedActive.Editable && refreshedActive.Alias=="拾取" && refreshedActive.Actual=="F20","refresh lost alias");
            descriptor=Path.Combine(root,"adapters","AutoPick2.pkma");
            WriteTest(descriptor,"FirstNamedBindV1 AutoPick2 "+Catalog.AutoPickHash+" ToggleAutoPick\n");
            reject(active,activeRows,request);
            var conflict=new Catalog(root,local,"en",true);
            Assert(conflict.Rows.Single(r=>r.Identity==row.Identity).Stale,"descriptor overrides dedicated source");
            conflict.Commit();
            Assert(new Settings(root).Checksum==checksum,"descriptor lost saved alias or override");
            File.Delete(descriptor);
            File.AppendAllText(cfg,"\n-- changed\n",new UTF8Encoding(false));
            model=new Catalog(root,local,"en",true);
            row=model.Rows.Single(r=>r.Source==Catalog.AutoPick && r.Id=="ToggleAutoPick");
            Assert(!row.Editable && row.Phase==Phase.Invalid && row.Target=="F20" &&
                new Settings(root).Values.ContainsKey(row.Identity),"autopick config drift");
            model.Commit();
            var kept=new Settings(root);
            Assert(kept.Values.ContainsKey(row.Identity) && kept.Values[row.Identity].Target=="F20" &&
                kept.Values[row.Identity].Alias=="拾取","autopick stale override preserved");
            // Cross-restart config drift (5000 -> 4500) keeps the old record and
            // stops uncertain application rather than migrating it.
            File.WriteAllText(cfg,File.ReadAllText(cfg).Replace("AUTO_PICKUP_RADIUS=5000","AUTO_PICKUP_RADIUS=4500"),new UTF8Encoding(false));
            string driftCfgHash=Settings.Fingerprint(cfg);
            string driftBaseline=baseline.Replace(cfgHash,driftCfgHash).Replace("config inherit","config "+checksum);
            writeState(driftBaseline,activeRows,request);
            model=new Catalog(root,local,"en",true);
            row=model.Rows.Single(r=>r.Source==Catalog.AutoPick && r.Id=="ToggleAutoPick");
            Assert(!row.Editable && row.Phase==Phase.Invalid && row.Target=="F20" && row.Alias=="拾取",
                "autopick cross-restart config drift");
            string driftSerialized=NativeData.Serialize(model);
            Assert(!driftSerialized.Split('\n').Any(line=>line.Contains("\tbind\t") && line.StartsWith(Catalog.AutoPick+"\t",StringComparison.Ordinal)),
                "autopick drift exported bind");
            int driftIndex=model.Rows.IndexOf(row)+1;
            var driftRequest=Settings.Utf8.GetBytes("PKMA1\t0123456789ABCDEF\t"+
                driftSerialized.Split('\t')[1]+"\n"+driftIndex.ToString(CultureInfo.InvariantCulture)+"\tF20\t-\n");
            Assert(NativeData.CommitRequest(model,driftRequest,"0123456789ABCDEF",Settings.Digest(driftRequest))==6,
                "autopick drift accepted native save");
            model.Commit();
            Assert(new Settings(root).Values.ContainsKey(row.Identity) &&
                new Settings(root).Values[row.Identity].Target=="F20" &&
                new Settings(root).Values[row.Identity].Hash==activeBinding,
                "autopick drift record not migrated");
            // A locked config.lua downgrades only AutoPick2; other rows and the
            // saved override/alias survive.
            writeState(baseline,rows,"Mod 'PalKeyManager' has enabled.txt\n");
            using(var lockedConfig=new FileStream(cfg,FileMode.Open,FileAccess.Read,FileShare.None)) {
                var lockedModel=new Catalog(root,local,"en",true);
                Assert(!lockedModel.Rows.Any(r=>r.Source==Catalog.AutoPick && r.Editable),
                    "locked config source editable");
                var lockedRow=lockedModel.Rows.FirstOrDefault(r=>r.Identity==row.Identity);
                Assert(lockedRow!=null && lockedRow.Target=="F20" && lockedRow.Alias=="拾取",
                    "locked config lost saved override/alias");
                Assert(!NativeData.Serialize(lockedModel).Split('\n').Any(line=>
                    line.Contains("\tbind\t") && line.StartsWith(Catalog.AutoPick+"\t",StringComparison.Ordinal)),
                    "locked config exported bind");
            }
            Console.WriteLine("AutoPick2 catalog and permissions OK");
        } finally {Directory.Delete(dir,true);}
    }
    static int RunCmd(string args){
        using(var p=Process.Start(new ProcessStartInfo("cmd.exe",args){
            UseShellExecute=false,CreateNoWindow=true})) {
            p.WaitForExit();
            return p.ExitCode;
        }
    }
    static void PathSafety(string package){
        string dir=Path.Combine(AppDomain.CurrentDomain.BaseDirectory,"paths-"+Guid.NewGuid().ToString("N"));
        string outside=Path.Combine(dir,"outside");
        string outsideScripts=Path.Combine(outside,"Scripts");
        string ue=Path.Combine(dir,@"game\Mods\NativeMods\UE4SS");
        string mods=Path.Combine(ue,"Mods");
        string root=Path.Combine(mods,"PalKeyManager");
        string local=Path.Combine(dir,"profile");
        string fixture=Path.GetFullPath(Path.Combine(package,@"..\tests\Mods\AutoPick2\Scripts"));
        string link=Path.Combine(mods,"AutoPick2");
        try{
            Directory.CreateDirectory(outsideScripts);
            Directory.CreateDirectory(root);
            Directory.CreateDirectory(local);
            File.Copy(Path.Combine(fixture,"main.lua"),Path.Combine(outsideScripts,"main.lua"),true);
            File.Copy(Path.Combine(fixture,"config.lua"),Path.Combine(outsideScripts,"config.lua"),true);
            int made=RunCmd("/c mklink /J \""+link+"\" \""+outside+"\"");
            Assert(made==0,"junction create");
            string main=Path.Combine(outsideScripts,"main.lua"),cfg=Path.Combine(outsideScripts,"config.lua");
            string cfgHash=Settings.Fingerprint(cfg);
            Assert(Settings.Fingerprint(main)==Catalog.AutoPickHash,"junction fixture hash");
            Assert(!Settings.PathChainSafe(mods,cfg),"junction path accepted");
            Assert(Settings.TryFingerprint(cfg,mods)=="","junction fingerprint leaked");
            Assert(!Settings.PathChainSafe(mods,Path.Combine(mods,@"..\outside\Scripts\config.lua")),"lexical escape accepted");
            WriteTest(Path.Combine(root,"enabled.txt"),"");
            WriteTest(Path.Combine(root,"language.txt"),"en");
            WriteTest(Path.Combine(root,@"dlls\main.dll"),"dll");
            WriteTest(Path.Combine(mods,"mods.txt"),"PalKeyManager : 1\nAutoPick2 : 1\n");
            WriteTest(Path.Combine(ue,"UE4SS.log"),"Mod 'PalKeyManager' has enabled.txt\n");
            string rows="vk\tmask\tkind\tsource\n76\t262144\t1\tAutoPick2\n";
            string session="1 config inherit\n1 start AutoPick2\n1 settings AutoPick2 "+cfgHash+
                "\n1 direct AutoPick2 "+Catalog.AutoPickHash+" ToggleAutoPick=ALT+L\n1 start PalKeyManager\n1 snapshot rows=1\n";
            WriteTest(Path.Combine(root,"snapshot.tsv"),rows);
            WriteTest(Path.Combine(root,"session.log"),session);
            var now=DateTime.UtcNow;
            File.SetLastWriteTimeUtc(Path.Combine(root,@"dlls\main.dll"),now.AddSeconds(-10));
            File.SetLastWriteTimeUtc(Path.Combine(root,"snapshot.tsv"),now.AddSeconds(-5));
            File.SetLastWriteTimeUtc(Path.Combine(root,"session.log"),now.AddSeconds(-1));
            var model=new Catalog(root,local,"en",true);
            Assert(!model.Rows.Any(r=>r.Source==Catalog.AutoPick && r.Editable),"junction source editable");
            Assert(model.Rows.Any(r=>r.Source==Catalog.AutoPick && r.Unknown && !r.Editable),"junction source did not degrade to read-only");
            Console.WriteLine("AutoPick2 path/reparse guards OK");
        } finally {
            try { RunCmd("/c rmdir \""+link+"\""); } catch {}
            try { if(Directory.Exists(dir)) Directory.Delete(dir,true); } catch {}
        }
    }
    static void RegistrationSites(){
        string dir=Path.Combine(AppDomain.CurrentDomain.BaseDirectory,"sites-"+Guid.NewGuid().ToString("N"));
        string ue=Path.Combine(dir,@"game\Mods\NativeMods\UE4SS");
        string mods=Path.Combine(ue,"Mods"),root=Path.Combine(mods,"PalKeyManager");
        string config=Path.Combine(mods,@"FreshMod\Scripts\config.lua");
        string main=Path.Combine(mods,@"FreshMod\Scripts\main.lua");
        string order=Path.Combine(mods,"mods.txt"),log=Path.Combine(ue,"UE4SS.log");
        string entry="local cfg=require('config')\nlocal function Panel() end\nRegisterKeyBind(Key[cfg.Key],Panel)\n"+
            "pcall(RegisterKeyBindAsync, Key.F13, function() print('pin') end)\n";
        const string cfg="return {Key='F13'}";
        const string identity="Inline_1234567890ABCDEF1234567890ABCDEF";
        const string nonce="0123456789ABCDEF";
        try {
            WriteTest(main,entry);WriteTest(config,cfg);
            WriteTest(order,"FreshMod : 1\n");WriteTest(Path.Combine(root,"enabled.txt"),"");
            string hash=Settings.Fingerprint(main),settings=Settings.Digest(Settings.Utf8.GetBytes("config.lua:"+Settings.Fingerprint(config)+"\n"));
            string plan="1 start FreshMod\n2 sites FreshMod "+hash+" "+settings+" 123_456 Call_Panel=3 "+identity+
                "=4\n3 observe FreshMod\n4 start PalKeyManager\n";
            string evidence="Mod 'PalKeyManager' has enabled.txt\n[2026-12-19 12:00:00] [Lua] [PalKeyManager] site FreshMod/Call_Panel 124 0 = 123_456\n"+
                "[Lua] [PalKeyManager] site FreshMod/"+identity+" 124 0 = 123_456\n";
            string shared="124\t0\t1\tOther\n",one="124\t0\t1\tFreshMod\n",baseline=one+one+shared;
            Catalog Read(string rows,string calls,string sites,string checksum="inherit",bool verified=true){
                string text="vk\tmask\tkind\tsource\n"+rows;
                WriteTest(log,calls);WriteTest(Path.Combine(root,"snapshot.tsv"),text);
                string publication="5 snapshot rows="+rows.Count(c=>c=='\n')+
                    (verified?" sha256="+Settings.Digest(Settings.Utf8.GetBytes(text)):"")+"\n";
                WriteTest(Path.Combine(root,"session.log"),"0 config "+checksum+"\n"+sites+publication);
                return new Catalog(root,dir,"en",true);
            }
            int Send(Catalog model,string rows){
                string header="PKMA1\t"+nonce+"\t"+NativeData.Serialize(model).Split('\t')[1]+"\n";
                byte[] data=Settings.Utf8.GetBytes(header+rows);
                return NativeData.CommitRequest(model,data,nonce,Settings.Digest(data));
            }
            var initial=Read(baseline,evidence,plan);
            Assert(initial.Rows.Count(r=>r.Editable)==2 && initial.Rows[0].Name=="Panel" &&
                initial.Rows[0].Risks.Count==2 && initial.Rows[1].Name.Contains("line 4"),"matched sites and same-key conflict");
            var hinted=Read(baseline,evidence,plan.Replace("=4","=4,PinHotkey"));
            Assert(hinted.Rows[1].Name=="PinHotkey" && hinted.Rows[1].Identity==initial.Rows[1].Identity,"config key display hint");
            void Reject(Catalog model){
                Assert(!model.Rows.Any(r=>r.Editable) && !NativeData.Serialize(model).Contains("\tbind\t"),"unproven site editable");
                Assert(Send(model,"1\tF20\t-\n")!=0,"unproven site saved");
            }
            Reject(Read(baseline,evidence,plan,verified:false));
            Reject(Read(baseline,evidence,plan+plan));
            Reject(Read(baseline,evidence+evidence,plan));
            Reject(Read(baseline,evidence.Replace("123_456","321_456"),plan));
            Reject(Read(baseline,evidence.Replace("124 0 =","124 65536 ="),plan));
            Reject(Read(baseline,evidence.Replace(identity,"Call_Panel"),plan));
            Reject(Read(baseline,evidence,plan.Replace("=4","=3")));
            Reject(Read(one+shared,evidence,plan));
            Reject(Read(baseline+one,evidence,plan));
            Reject(Read(baseline.Replace("1\tFreshMod","0\tFreshMod"),evidence,plan));
            WriteTest(config,cfg+" ");Reject(Read(baseline,evidence,plan));WriteTest(config,cfg);
            string helper=Path.Combine(Path.GetDirectoryName(config),"defaults.lua");
            WriteTest(helper,"return {}");Reject(Read(baseline,evidence,plan));File.Delete(helper);
            WriteTest(main,entry+" ");Reject(Read(baseline,evidence,plan));WriteTest(main,entry);
            WriteTest(order,"FreshMod : 0\n");Reject(Read(baseline,evidence,plan));WriteTest(order,"FreshMod : 1\n");
            string spec=Path.Combine(root,@"adapters\FreshMod.pkma");
            WriteTest(spec,"invalid");Reject(Read(baseline,evidence,plan));File.Delete(spec);
            initial=Read(baseline,evidence,plan);
            Assert(Send(initial,"1\tCONTROL+XBUTTON_ONE\t-\n2\tOFF\t-\n")==0,"save sites");
            var pending=Read(baseline,evidence,plan);
            Assert(pending.Rows[0].Phase==Phase.Pending && pending.Rows[1].Phase==Phase.Pending &&
                pending.Config.Values.Count==2 && pending.Rows[0].Hash==Settings.BindingHash(hash,settings),"sites pending");
            var active=Read("5\t131072\t1\tFreshMod\n"+shared,evidence.Replace("Panel 124 0 =","Panel 124 0 CONTROL+XBUTTON_ONE")
                .Replace(identity+" 124 0 =",identity+" 124 0 OFF"),plan,pending.Config.Checksum);
            Assert(active.Rows[0].Actual=="CONTROL+XBUTTON_ONE" && active.Rows[1].Actual=="OFF" &&
                active.Rows.Count(r=>r.Phase==Phase.Active)==2 && active.Rows[2].Unknown,"reconcile OFF and mouse");
            Assert(Send(active,"1\t=\t-\n2\t=\t-\n")==0,"restore sites");
            var restored=Read(baseline,evidence,plan,new Settings(root).Checksum);
            Assert(restored.Rows.Count(r=>r.Phase==Phase.Inherited)==2 && restored.Config.Values.Count==0 &&
                File.ReadAllText(main)==entry && File.ReadAllText(config)==cfg,"restored original scripts untouched");
            File.Delete(config);
            Assert(Read(baseline,evidence,plan.Replace(settings,"-")).Rows.Count(r=>r.Editable)==2,"optional config");
            string delayed=plan.Replace(settings,"-").Replace("Inline_","Late_").Replace("Call_Panel","Late_"+new string('A',32));
            string receipts=evidence.Replace("Inline_","Late_").Replace("Call_Panel","Late_"+new string('A',32));
            Reject(Read(one+shared,receipts.Substring(0,receipts.LastIndexOf("[Lua]",StringComparison.Ordinal)),delayed));
            var later=Read(baseline,receipts,delayed);
            Assert(later.Rows[1].Editable && later.Rows[1].Reason.Contains("initialization"),"late registration");
            string runtime=plan.Replace(settings,"-").Replace(" sites "," runtime ").Replace("Call_Panel=3","Dyn_3=3").Replace(identity,"Poll_4");
            string calls=evidence.Replace("Call_Panel","Dyn_3_Open").Replace(identity+" 124","Poll_4 76");
            var polled=Read(one+shared,calls,runtime);
            Assert(polled.Rows[0].Name=="Open" && polled.Rows[1].Poll && polled.Rows[1].Actual=="L","dynamic and polled");
            Assert(Catalog.InsightListeners(new[]{"SHIFT+TAB","W","F24"}.ToList()) &&
                !Catalog.InsightListeners(new[]{"W","W"}.ToList()) &&
                !Catalog.InsightListeners(new[]{"F6"}.ToList()),"Insight extra listeners");
            Assert(Send(polled,"2\tALT+L\t-\n")!=0,"polling modifier");
            Reject(Read(one+shared,calls.Replace("Dyn_3_Open","Dyn_2_Open"),runtime));
            Reject(Read(one+shared,calls+calls,runtime));
            string helperFile=Path.Combine(mods,@"FreshMod\Scripts\input\router.lua");
            WriteTest(helperFile,"return {}");
            string tree=Settings.Digest(Settings.Utf8.GetBytes("input/router.lua:"+Settings.Fingerprint(helperFile)+"\n"));
            string modules=runtime.Replace(" runtime "," modules ").Replace(" - 123_456"," "+tree+" 123_456")
                .Replace("Dyn_3=3 Poll_4=4","Dyn_1=1");
            string moduleLog=calls.Substring(0,calls.LastIndexOf("[Lua]",StringComparison.Ordinal)).Replace("Dyn_3_Open","Dyn_1_M2_L7_C1_L2");
            Assert(Read(one+shared,moduleLog,modules).Rows.Count(r=>r.Editable)==1,"nested registration");
            Reject(Read(one+shared,moduleLog+moduleLog,modules));
            WriteTest(helperFile,"return {changed=true}");
            Reject(Read(one+shared,moduleLog,modules));
            string mixedPlan=plan.Replace(settings,"-").Replace(identity,"Poll_4");
            string mixedLog=calls.Replace("Dyn_3_Open","Call_Panel");
            var mixed=Read(one+shared,mixedLog,mixedPlan);
            Assert(mixed.Rows[0].Editable && mixed.Rows[1].Poll && mixed.Rows[1].Actual=="L","mixed input sources");
            Assert(Read(one+shared,mixedLog.Substring(0,mixedLog.LastIndexOf("[Lua]",StringComparison.Ordinal)),mixedPlan)
                .Rows.Count(r=>r.Editable)==1,"poll query not reached yet");
            Reject(Read(shared,mixedLog,mixedPlan));
            Reject(Read(one+shared,mixedLog.Replace("Poll_4","Poll_3"),mixedPlan));
            string dll=Path.Combine(dir,@"game\Pal\Binaries\Win64\FreshNative.dll");
            string pak=Path.Combine(dir,@"game\Pal\Content\Paks\LogicMods\FreshBP.pak");
            WriteTest(dll,"fresh");WriteTest(pak,"delegate");
            string nativePlan="1 start PalKeyManager\n2 route Bin-FreshNative "+Settings.Fingerprint(dll)+" Cpp_123 F13 F13 -\n";
            string dllRows="124\t0\t2\tBin-FreshNative\n";
            string bpPlan="3 route BP-FreshBP "+Settings.Fingerprint(pak)+" BPKey_"+new string('B',32)+" L L Open\n";
            var routed=Read(dllRows+shared,evidence,nativePlan+bpPlan);
            Assert(routed.Rows.Count(r=>r.Editable)==2 && routed.Rows[0].Actual=="F13" && routed.Rows[1].Blueprint &&
                routed.Rows[1].Actual=="L" && routed.Rows[1].Name=="Open","DLL and blueprint");
            Assert(Send(routed,"2\tOFF\t-\n")!=0 && Send(routed,"2\tALT+F14\t-\n")!=0,"blueprint limitations");
            Reject(Read(shared,evidence,nativePlan));
            Reject(Read(dllRows+shared,evidence,nativePlan.Replace("Cpp_123","Cpp_bad")));
            WriteTest(pak,"updated");WriteTest(dll,"updated");
            Reject(Read(dllRows+shared,evidence,nativePlan+bpPlan));
            string bridge=Path.Combine(dir,@"game\Pal\Content\Paks\LogicMods\FreshMod.pak");
            WriteTest(bridge,"action map");
            string mapPlan="1 start FreshMod\n2 keymap FreshMod "+hash+" "+Settings.Fingerprint(bridge)+
                " 123_456\n3 observe FreshMod\n4 start PalKeyManager\n";
            string prefix="[Lua] [PalKeyManager] keymap FreshMod 123_456 ";
            string mapLog="Mod 'PalKeyManager' has enabled.txt\n"+prefix+"2 Map_open,Open,ADD,ADD Map_close,Close,F13,F13\n";
            var mapped=Read(shared,mapLog,mapPlan);
            Assert(mapped.Rows.Count(r=>r.ActionMap && r.Editable)==2 && mapped.Rows[0].Actual=="ADD" &&
                mapped.Rows[1].Risks.Count==1,"synchronized action table");
            Reject(Read(shared,mapLog+prefix+"invalid\n",mapPlan));
            Reject(Read(shared,mapLog.Replace(" Map_close,Close,F13,F13",""),mapPlan));
            Reject(Read(shared,mapLog.Replace("123_456","654_321"),mapPlan));
            Reject(Read(shared,mapLog.Replace("Map_close","Map_open"),mapPlan));
            Reject(Read(shared,mapLog.Replace("F13,F13","F13,ADD"),mapPlan));
            Reject(Read(shared,mapLog,mapPlan,"inherit",false));
            Reject(Read(shared,mapLog,mapPlan.Replace("4 start PalKeyManager\n","")));
            Reject(Read(shared,mapLog,mapPlan+"5 stop PalKeyManager\n"));
            Reject(Read(shared,mapLog.Replace("ADD,ADD","ADD,ALT+ESCAPE"),mapPlan));
            Reject(Read(one+shared,mapLog,mapPlan));
            Assert(Send(mapped,"1\tF13\t-\n")!=0 && Send(mapped,"1\tALT+ESCAPE\t-\n")!=0,"ambiguous or unsupported map target");
            Assert(Send(mapped,"1\tF13\t-\n2\tADD\t-\n")==0,"atomic swap");
            var swap=Read(shared,mapLog.Replace("ADD,ADD","ADD,F13").Replace("F13,F13","F13,ADD"),mapPlan,new Settings(root).Checksum);
            Assert(swap.Rows[0].Phase==Phase.Active && swap.Rows[1].Actual=="ADD","swapped actions");
            Assert(Send(swap,"1\t=\t-\n2\t=\t-\n")==0,"restore action map");
            WriteTest(bridge,"other package");
            Reject(Read(shared,mapLog,mapPlan));
            Console.WriteLine("Action map identity, invalidation, conflict, swap and restore OK");
            Console.WriteLine("Runtime registration catalog, guards, native save and restore OK");
        }finally{Directory.Delete(dir,true);}
    }
    static void UnknownLabels(string package){
        string dir=Path.Combine(AppDomain.CurrentDomain.BaseDirectory,"unknown-"+Guid.NewGuid().ToString("N"));
        string ue=Path.Combine(dir,@"game\Mods\NativeMods\UE4SS");
        string root=Path.Combine(ue,@"Mods\PalKeyManager");
        string source=Path.Combine(ue,@"Mods\Example\Scripts\main.lua");
        Directory.CreateDirectory(Path.GetDirectoryName(source));
        Directory.CreateDirectory(Path.Combine(root,"locales"));
        try {
            foreach(string lang in new[]{"zh-Hans","en"})
                File.Copy(Path.Combine(package,"locales",lang+".json"),Path.Combine(root,"locales",lang+".json"));
            File.WriteAllText(source,"-- fixture only");
            File.WriteAllText(Path.Combine(root,"enabled.txt"),"");
            File.WriteAllText(Path.Combine(ue,"UE4SS.log"),"Mod 'PalKeyManager' has enabled.txt");
            string snap=Path.Combine(root,"snapshot.tsv");
            string rows="vk\tmask\tkind\tsource\n119\t0\t1\tExample\n120\t0\t1\tExample\n120\t0\t1\tExample\n";
            File.WriteAllText(snap,rows);
            File.WriteAllText(Path.Combine(root,"session.log"),"1 snapshot rows=3");
            var ui=new Shell(root,dir,"zh-Hans");
            var list=ui.Data.Rows.Where(r=>r.Unknown).ToArray();
            list[0].Target="F9";
            ui.Control<TextBox>("Search").Text="Example";
            Click(ui,"Apply");
            Assert(ui.Control<Grid>("Question").Visibility==Visibility.Visible,"collision prompt");
            ui.Navigate(0x2000);
            Assert(ui.Control<Grid>("Question").Visibility==Visibility.Collapsed && !File.Exists(Path.Combine(root,"overrides.pkm")),"back cancels prompt");
            Click(ui,"Cancel");
            Assert(list.Length==3 && list[0].Label=="未知按键 1" && list[1].Identity!=list[2].Identity,"anonymous rows");
            foreach(var row in list.Take(2)){
                ui.Edit(row,null);
                Assert(!row.Editable && ui.Control<StackPanel>("Editable").Visibility==Visibility.Collapsed,"readonly");
                ui.Control<TextBox>("Alias").Text="昵称 "+row.Original;
                Click(ui,"Confirm");
            }
            Click(ui,"Apply");
            var en=new Catalog(root,dir,"en");
            string native=NativeData.Serialize(en);
            Assert(native.StartsWith("PKMN1\t") && native.Contains("昵称 F8") && native.Contains("\tlabel\t"),"native labels");
            Assert(native.Split('\n').Skip(1).Where(x=>x.Length!=0).All(x=>x.Split('\t').Length==13),"native schema");
            Assert(native==NativeData.Serialize(new Catalog(root,dir,"en")),"stable revision");
            Assert(en.Rows.Count(r=>r.Alias!="")==2 && en.Rows.All(r=>r.Target=="="),"alias only");
            DateTime stamp=File.GetLastWriteTimeUtc(snap);
            File.SetLastWriteTimeUtc(snap,stamp.AddSeconds(-1));
            var again=new Catalog(root,dir,"en");
            Assert(again.Rows.Count(r=>r.Alias!="")==1 && again.Rows.Single(r=>r.Original=="F8").Label=="昵称 F8","no duplicate carryover");
            Assert(File.ReadAllText(source)=="-- fixture only" && File.ReadAllText(snap)==rows,"untouched");
            File.WriteAllText(source,"-- changed");
            Assert(new Catalog(root,dir,"en").Rows.All(r=>r.Alias==""),"source changed");
            File.WriteAllText(source,"-- fixture only");
            File.SetLastWriteTimeUtc(snap,stamp);
            NativeRequests(root,dir);
            // The in-game page can save while the fallback editor is still open.
            ui.Edit(ui.Data.Rows[0],null);
            ui.Control<TextBox>("Alias").Text="未应用";
            Click(ui,"Confirm");
            Click(ui,"Refresh");
            Assert(ui.Control<Grid>("Question").Visibility==Visibility.Visible &&
                ui.Data.Rows[0].Alias=="未应用","refresh must protect pending edits");
            Click(ui,"PromptBack");
            Click(ui,"Cancel");
            Click(ui,"Refresh");
            Assert(ui.Control<Grid>("Question").Visibility==Visibility.Collapsed &&
                ui.Data.Config.Checksum==new Settings(root).Checksum,"refresh after discarding stale edits");
            WriteTest(snap,rows.Replace("Example","测试模组"));
            WriteTest(Path.Combine(root,"session.log"),"1 snapshot rows=3 sha256="+Settings.Fingerprint(snap));
            var unicode=new Catalog(root,dir,"zh-Hans");
            Assert(unicode.OnlineSnapshot && unicode.Rows.Count(r=>r.Source=="测试模组" && r.Unknown && !r.Editable)==3,
                "UTF-8 snapshot must retain read-only source names");
            Console.WriteLine("Unknown labels OK");
        } finally {Directory.Delete(dir,true);}
    }
    [STAThread] public static int Main(string[] args){
        try{
            var app=new Application();
            if(args.Length==1){UnknownLabels(args[0]);AutoPickCatalog(args[0]);PathSafety(args[0]);RegistrationSites();}
            if(args.Length==4 && args[3]=="--direct-lab"){DirectLab(args);return 0;}
            if(args.Length==4 && args[3]=="--label-lab"){
                var host=Path.GetFullPath(Path.Combine(args[0],@"..\..\..\..\.."));
                Assert(host.EndsWith(@"\work\lab\game") && File.Exists(Path.Combine(host,"pkm-lab-only")),"lab only");
                var shell=new Shell(args[0],args[1],"zh-Hans");
                var observed=shell.Data.Rows.First(r=>r.Unknown && r.Source=="DirectConditional" && r.Original=="F17");
                Assert(!observed.Editable && observed.Name.StartsWith("未知按键 "),"unknown entry");
                Assert(shell.Data.Rows.Single(r=>r.Id=="TogglePanel").Actual=="F14","existing mapping");
                if(observed.Alias==""){
                    shell.Edit(observed,null);
                    shell.Control<TextBox>("Alias").Text="测试别名";
                    Render(shell,1000,715,Path.Combine(args[2],"rename.png"));
                    Click(shell,"Confirm"); Click(shell,"Apply");
                }
                var check=new Catalog(args[0],args[1],"en");
                Assert(check.Rows.Single(r=>r.Unknown && r.Identity==observed.Identity).Label=="测试别名","persisted label");
                Assert(check.Rows.Single(r=>r.Id=="TogglePanel").Target=="F14","mapping preserved");
                Console.WriteLine("Label and binding OK");return 0;
            }
            if(args.Length==4 && args[3]=="--lab") {
                Exercise(new Shell(args[0],args[1],"zh-Hans"));return 0;
            }
            Assert(Chord.Normalize("shift+ctrl+num_one")=="CONTROL+SHIFT+NUM_ONE","normalize");
            Assert(Chord.Normalize("ALT+ALT+F7")==null,"duplicate");
            Row a=new Row{Target="SHIFT+F8",Source="one"},b=new Row{Target="F8",Source="two"};
            Assert(!Row.Overlap(a,b),"exact modifiers");b.Poll=true;
            Assert(Row.Overlap(a,b),"polled");
            b.Pad=true;Assert(!Row.Overlap(a,b),"devices");
            b.Pad=false;a.Context="menu";b.Context="play";Assert(!Row.Overlap(a,b),"context");
            var test=Path.Combine(AppDomain.CurrentDomain.BaseDirectory,"case-"+Guid.NewGuid().ToString("N"));
            Directory.CreateDirectory(test);
            var sample=new Override{Source=Catalog.Panel,Hash=Catalog.PanelHash,Id="TogglePanel",Original="F8",Target="F14",Alias="面板 · Nearby"};
            var file=Path.Combine(test,"overrides.pkm");
            var c=new Settings(test);
            c.Save(new[]{sample});
            var next=new Settings(test);
            Assert(next.Values[sample.Identity].Alias==sample.Alias,"alias");
            using(var locked=File.Open(file,FileMode.Open,FileAccess.Read,FileShare.Read)){
                bool denied=false;
                try{c.Save(new Override[0]);}catch(IOException){denied=true;}
                Assert(denied && new Settings(test).Checksum==next.Checksum,"rollback");
            }
            c.Save(new Override[0]);
            Assert(new Settings(test).Values.Count==0,"restore");
            File.AppendAllText(file,"bad");
            Assert(new Settings(test).Invalid,"corrupt");
            string blank="PKM2\n"+sample.Encode()+"\n\n";
            WriteTest(file,Settings.Digest(Settings.Utf8.GetBytes(blank))+"\n"+blank);
            Assert(new Settings(test).Invalid,"blank record rejected by startup reader");
            File.Delete(file);Directory.Delete(test);
            string root=args[0],local=args.Length>1?args[1]:"";
            foreach(var lang in new[]{"zh-Hans","en"}){
                var ui=new Shell(root,local,lang);
                Console.WriteLine(lang+" actions="+ui.Data.Rows.Count+" editable="+ui.Data.Rows.Count(r=>r.Editable));
                if(args.Length>2){
                    string stem=Path.Combine(args[2],lang);
                    Render(ui,1000,715,stem+".png");
                    var row=ui.Data.Rows.First(r=>r.Editable);
                    ui.Edit(row,null);
                    Render(ui,800,540,stem+"-edit.png");
                    ui.Navigate(0x2000);
                    Assert(ui.Control<Grid>("Editor").Visibility==Visibility.Collapsed,"cancel");
                }
            }
            Console.WriteLine("UI tests passed");return 0;
        }catch(Exception e){Console.Error.WriteLine(e);return 1;}
    }
}
}
