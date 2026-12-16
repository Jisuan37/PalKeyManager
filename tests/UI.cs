using System;
using System.IO;
using System.Linq;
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
        Assert(ui.Rows.Single(r=>r.Source=="DirectOther").Editable,"other source");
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
            File.WriteAllText(Path.Combine(root,"session.log"),"snapshot rows=3");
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
            Console.WriteLine("Unknown labels OK");
        } finally {Directory.Delete(dir,true);}
    }
    [STAThread] public static int Main(string[] args){
        try{
            var app=new Application();
            if(args.Length==1)UnknownLabels(args[0]);
            if(args.Length==4 && args[3]=="--direct-lab"){DirectLab(args);return 0;}
            if(args.Length==4 && args[3]=="--label-lab"){
                var host=Path.GetFullPath(Path.Combine(args[0],@"..\..\..\..\.."));
                Assert(host.EndsWith(@"\work\lab\game") && File.Exists(Path.Combine(host,"pkm-lab-only")),"lab only");
                var shell=new Shell(args[0],args[1],"zh-Hans");
                var observed=shell.Data.Rows.Single(r=>r.Unknown && r.Source=="BPModLoaderMod");
                Assert(!observed.Editable && observed.Name.StartsWith("未知按键 "),"unknown entry");
                Assert(shell.Data.Rows.Single(r=>r.Id=="TogglePanel").Actual=="F14","existing mapping");
                if(observed.Alias==""){
                    shell.Edit(observed,null);
                    shell.Control<TextBox>("Alias").Text="测试别名";
                    Render(shell,1000,715,Path.Combine(args[2],"rename.png"));
                    Click(shell,"Confirm"); Click(shell,"Apply");
                }
                var check=new Catalog(args[0],args[1],"en");
                Assert(check.Rows.Single(r=>r.Unknown && r.Source=="BPModLoaderMod").Label=="测试别名","persisted label");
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
