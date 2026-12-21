using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Web.Script.Serialization;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Markup;
using System.Windows.Media;
using System.Windows.Threading;

namespace PKM {
internal sealed partial class Shell {
    internal readonly Window Window;
    internal Catalog Data;
    readonly string root,local;
    string lang;
    readonly HashSet<string> collapsed=new HashSet<string>();
    Dictionary<string,string> words;
    readonly List<string> filters=new List<string>(),choices=new List<string>();
    bool pad,refreshing;
    bool showMenu,closing;
    Action proceed;
    IInputElement priorFocus;
    bool Asking=>Control<Grid>("Question").Visibility==Visibility.Visible;
    Row editing;
    Button returnTo;
    int countdown;
    bool waitRelease;
    readonly DispatcherTimer clock=new DispatcherTimer{Interval=TimeSpan.FromMilliseconds(100)};
    internal T Control<T>(string name) where T:FrameworkElement => (T)Window.FindName(name);
    Button Btn(string name)=>Control<Button>(name);
    TextBox Box(string name)=>Control<TextBox>(name);
    CheckBox Check(string name)=>Control<CheckBox>(name);
    ComboBox Combo(string name)=>Control<ComboBox>(name);
    TextBlock Text(string name)=>Control<TextBlock>(name);
    void On(string name,Action op)=>Btn(name).Click+=(s,e)=>op();
    static SolidColorBrush Color(string hex) {
        var brush=new SolidColorBrush((Color)ColorConverter.ConvertFromString(hex));brush.Freeze();return brush;
    }
    string T(string zh,string en)=>Data.T(zh,en);
    string L(string id)=>words[id];
    bool Dirty=>Data.Rows.Any(x=>x.Changed);
    internal Shell(string directory,string appData,string language=null) {
        root=directory;local=appData;lang=language;
        using(var stream=Assembly.GetExecutingAssembly().GetManifestResourceStream("Shell.xaml"))
            Window=(Window)XamlReader.Load(stream);
        var area=SystemParameters.WorkArea;
        Window.MinWidth=Math.Min(Window.MinWidth,area.Width);
        Window.MinHeight=Math.Min(Window.MinHeight,area.Height);
        Window.Width=Math.Min(Window.Width,area.Width);
        Window.Height=Math.Min(Window.Height,area.Height);
        On("KM",()=>Switch(false)); On("GP",()=>Switch(true));
        On("Language",()=>{lang=Data.English?"zh-Hans":"en";Reload(true);});
        On("PromptOK",()=>Answer(true));
        On("PromptBack",()=>Answer(false));
        On("Refresh",()=>{
            Reload(true);
        });
        On("Cancel",()=>{foreach(var r in Data.Rows)r.Revert();PopulateFilter();Draw();});
        On("Apply",Apply);
        On("Restore",()=> {
            foreach(var r in Data.Rows.Where(x=>x.Id!="")){r.Target="=";r.Alias="";}
            PopulateFilter();Draw();
        });
        On("Reset",()=>{editing.Target="=";editing.Alias="";EndEdit(true);});
        On("Capture",()=>{if(countdown>0)StopCapture();else BeginCapture();});
        On("Confirm",()=>{if(editing.Editable)editing.Target=Selected();editing.Alias=Box("Alias").Text.Trim();EndEdit(true);});
        On("Dismiss",()=>EndEdit(false));
        Box("Search").TextChanged+=(s,e)=>Draw();
        Combo("Filter").SelectionChanged+=(s,e)=>Draw();
        Check("Risks").Click+=(s,e)=>Draw();
        Combo("Choice").SelectionChanged+=(s,e)=>Preview();
        foreach(string m in new[]{"Ctrl","Shift","Alt"}) Check(m).Click+=(s,e)=>Preview();
        Window.PreviewKeyDown+=OnKeyDown;
        Window.PreviewKeyUp+=(s,e)=>{if(countdown>0)e.Handled=true;};
        Window.Deactivated+=(s,e)=>{StopCapture();clock.Stop();padWas=0xffff;};
        Window.Activated+=(s,e)=>clock.Start();
        Window.Closed+=(s,e)=>clock.Stop();
        Window.Closing+=(s,e)=>{
            if(closing)return;
            if(Asking){e.Cancel=true;Answer(false);return;}
            if(!Dirty && editing==null)return;
            e.Cancel=true;
            Ask(T("放弃未应用的修改并关闭？","Discard pending edits and close?"),()=>{closing=true;Window.Close();});
        };
        clock.Tick+=(s,e)=>Tick();
        Reload(false);
    }
    void Ask(string message,Action action){
        if(Asking)return;
        StopCapture();
        proceed=action;
        priorFocus=Keyboard.FocusedElement;
        Control<Grid>("Body").IsEnabled=Control<Grid>("Editor").IsEnabled=false;
        Text("PromptText").Text=message;
        Btn("PromptBack").Content=action==null?T("关闭","Close"):L("cancel");
        Btn("PromptOK").Content=T("继续","Continue");
        Btn("PromptOK").Visibility=action==null?Visibility.Collapsed:Visibility.Visible;
        Control<Grid>("Question").Visibility=Visibility.Visible;
        Control<ScrollViewer>("PromptScroll").ScrollToTop();
        Btn("PromptBack").Focus();
    }
    void Answer(bool accept){
        if(!Asking)return;
        var cb=proceed;
        proceed=null;
        Control<Grid>("Question").Visibility=Visibility.Collapsed;
        Control<Grid>("Body").IsEnabled=editing==null;
        Control<Grid>("Editor").IsEnabled=true;
        priorFocus?.Focus();
        priorFocus=null;
        if(accept)cb?.Invoke();
    }
    void Error(string fact)=>Ask(fact,null);
    internal void Reload(bool preserve) {
        string query=Box("Search").Text;
        int index=Combo("Filter").SelectedIndex;
        string filter=index>=0 && index<filters.Count?filters[index]:"";
        var model=new Catalog(root,local,lang);
        if(preserve && Data!=null && Dirty) {
            if(model.Config.Checksum!=Data.Config.Checksum){Error(T("配置已变化，未应用的修改已保留。请撤销更改后刷新。","Configuration changed. Edits retained. Undo changes before refreshing."));return;}
            foreach(var row in Data.Rows.Where(r=>r.Changed)) {
                var match=model.Rows.FirstOrDefault(x=>x.Identity==row.Identity && x.Original==row.Original && x.Hash==row.Hash);
                if(match==null){Error(T("原绑定已变化，未应用的修改已保留。请撤销更改后刷新。","Baseline changed. Edits retained. Undo changes before refreshing."));return;}
                match.Target=row.Target;match.Alias=row.Alias;
            }
        }
        Data=model;
        words=new JavaScriptSerializer().Deserialize<Dictionary<string,string>>(File.ReadAllText(Path.Combine(root,"locales",Data.Language+".json")));
        Btn("Language").Content=T("English","简体中文");
        Btn("Refresh").Content=L("refresh");Btn("Restore").Content=L("all");
        Btn("KM").Content=L("keyboard");Btn("GP").Content=L("gamepad");
        Btn("Cancel").Content=T("撤销更改","Undo changes");Btn("Apply").Content=L("apply");
        Text("Subtitle").Text=T("按键管理    /    Steam · 本地配置","Key bindings    /    Steam · Local settings")+"    0.5.2";
        Text("SearchHint").Text=T("搜索功能、模组或按键","Search actions, mods, keys");
        AutomationProperties.SetName(Box("Search"),Text("SearchHint").Text);
        AutomationProperties.SetName(Combo("Filter"),L("choose"));
        Text("Action").Text=L("action");Text("Original").Text=L("original");Text("Custom").Text=L("custom");
        Check("Risks").Content=L("conflicts"); Btn("Refresh").ToolTip=T("重新读取配置和快照","Reload settings and snapshot");
        Switch(pad);
        Box("Search").Text=query;
        int matchIndex=filters.IndexOf(filter);
        if(matchIndex>=0)Combo("Filter").SelectedIndex=matchIndex;
    }
    void Switch(bool controller){
        pad=controller;
        Btn(pad?"KM":"GP").ClearValue(FrameworkElement.StyleProperty);
        Btn(pad?"GP":"KM").Style=(Style)Window.Resources["primary"];
        Box("Search").Clear();
        PopulateFilter();Draw();
        Control<ScrollViewer>("ListScroll").ScrollToTop();
    }
    void PopulateFilter(){
        refreshing=true;
        filters.Clear();filters.Add("");
        filters.AddRange(Data.Rows.Where(r=>r.Pad==pad).SelectMany(r=>new[]{r.Planned,r.Original}).Distinct().OrderBy(k=>k));
        Combo("Filter").ItemsSource=filters.Select(k=>k==""?T("所有按键","All keys"):Chord.Display(k)).ToArray();
        Combo("Filter").SelectedIndex=0;
        refreshing=false;
    }
    string State(Row r){
        if(r.Changed)return T("待应用","Unsaved");
        switch(r.Phase){
            case Phase.Active:return L("active");
            case Phase.Inherited:return T("使用原始按键","Using original key");
            case Phase.ReadOnly:return L("readOnly");
            case Phase.Invalid:return L("invalid");
            case Phase.Pending:return L("restart");
            default:return L("unknown");
        }
    }
    static TextBlock Caption(string txt,string color,int size=14) =>
        new TextBlock{Text=txt,Foreground=Color(color),FontSize=size,VerticalAlignment=VerticalAlignment.Center,TextTrimming=TextTrimming.CharacterEllipsis};
    string Warning(Row r)=>r.Risks.Count==0?"":T("可能重叠 · ","May overlap · ")+string.Join(", ",r.Risks.Select(b=>b.Source+" / "+b.Label));
    string Description(Row r)=>r.Source+(r.Id!="" && !r.Unknown?"  ·  "+r.Id:"")+"\n"+r.Reason+
        "\n"+L("original")+"   "+Chord.Display(r.Original)+"     "+T("上次匹配","Last matched")+"   "+(r.Actual==""?L("unknown"):Chord.Display(r.Actual));
    void Draw(){
        if(refreshing || Data==null)return;
        Data.Conflicts();
        var host=Control<StackPanel>("Rows");host.Children.Clear();
        string q=Box("Search").Text.Trim();
        Text("SearchHint").Visibility=q==""?Visibility.Visible:Visibility.Collapsed;
        string key=filters.ElementAtOrDefault(Combo("Filter").SelectedIndex)??"";
        bool only=Check("Risks").IsChecked==true;
        bool filtered=q!="" || key!="" || only;
        var shown=Data.Rows.Where(r=>r.Pad==pad && (!only || r.Risks.Count>0) && (key=="" || key==r.Original || key==r.Planned) &&
            string.Join(" ",r.Source,r.Name,r.Label,r.Id,r.Original,r.Planned,Chord.Display(r.Original),Chord.Display(r.Planned)).IndexOf(q,StringComparison.OrdinalIgnoreCase)>=0).ToList();
        foreach(var group in shown.GroupBy(r=>r.Source)) {
            string src=group.Key;
            bool closed=collapsed.Contains(src);
            var head=new Button{HorizontalContentAlignment=HorizontalAlignment.Stretch,Background=Color("#E7F2FA"),BorderBrush=Color("#E7F2FA"),Padding=new Thickness(14,8,14,8)};
            var strip=new DockPanel();
            var count=Caption(group.Count().ToString(),"#466B87",13);DockPanel.SetDock(count,Dock.Right);
            strip.Children.Add(count);
            var title=Caption((closed?"▸    ":"▾    ")+src,"#0D538A",14);
            title.FontWeight=FontWeights.SemiBold;
            strip.Children.Add(title);head.Content=strip;
            AutomationProperties.SetName(head,src);
            head.Click+=(s,e)=>{
                if(!collapsed.Remove(src))collapsed.Add(src);
                Draw();
                host.Children.OfType<Button>().FirstOrDefault(b=>AutomationProperties.GetName(b)==src)?.Focus();
            };
            host.Children.Add(head);
            if(closed)continue;
            var nav=group.Where(r=>r.Context!="global").ToArray();
            foreach(var r in group.Where(r=>r.Context=="global"))host.Children.Add(ActionRow(r));
            if(nav.Length>0){
                if(!filtered) {
                    var more=new Button{HorizontalContentAlignment=HorizontalAlignment.Left,Margin=new Thickness(10,4,10,5),
                        Content=(showMenu?"▾   ":"▸   ")+T("菜单和选择器","Menu and picker")+"   ·   "+nav.Length,
                        FontSize=13,Background=Color("#F3F8FB"),BorderBrush=Color("#E6EFF6")};
                    more.Click+=(s,e)=>{showMenu=!showMenu;Draw();};
                    host.Children.Add(more);
                }
                if(showMenu || filtered)foreach(var r in nav)host.Children.Add(ActionRow(r));
            }
        }
        if(shown.Count==0)host.Children.Add(new TextBlock{Margin=new Thickness(20),TextWrapping=TextWrapping.Wrap,
            Text=filtered?T("没有匹配项，试试其他筛选条件。","Nothing matches these filters."):
                T("未找到可显示的动作，请检查已启用的模组和上次启动记录。","No actions found. Check enabled mods and the last session.")});
        int dirty=Data.Rows.Count(r=>r.Changed);
        Btn("Cancel").IsEnabled=dirty>0; Btn("Apply").IsEnabled=dirty>0 && !Data.Config.Invalid;
        Btn("Restore").IsEnabled=Data.Rows.Any(r=>r.Id!="" && (r.Target!="=" || r.Alias!=""));
        Text("Status").Text=Data.Config.Invalid?T("覆盖文件损坏，原文件已保留。退出后移走 overrides.pkm","Corrupt overrides.pkm retained. Move it aside with the game closed."):
            !Data.Compatible?T("未匹配受支持的游戏或框架版本","Game or framework version not verified"):
            !Data.ManagerEnabled?T("管理器未启用","Manager disabled"):
            T($"显示 {shown.Count} 项   ·   {dirty} 项待应用",$"{shown.Count} shown   ·   {dirty} unsaved")+
            (Data.OnlineSnapshot?T("   ·   上次启动快照","   ·   Last launch"):T("   ·   未确认启动状态","   ·   Startup unconfirmed"));
        Text("Hint").Text=T("完整重启后生效。仅标注可能重叠，原模组提示可能保留旧键。","Restart to apply. Overlaps are provisional. Old prompts may remain.");
    }
    Button ActionRow(Row r) {
        var entry=new Button{HorizontalContentAlignment=HorizontalAlignment.Stretch,BorderBrush=Color("#E6EDF3"),
            BorderThickness=new Thickness(0,0,0,1),Padding=new Thickness(16,7,15,7),MinHeight=47,
            ToolTip=Description(r)+(r.Risks.Count>0?"\n"+Warning(r):"")};
        var grid=new Grid();
        foreach(var n in new[]{45,21,34})grid.ColumnDefinitions.Add(new ColumnDefinition{Width=new GridLength(n,GridUnitType.Star)});
        var left=new DockPanel{Margin=new Thickness(0,0,26,0)};
        if(r.Risks.Count>0){
            var alert=Caption(T("可能重叠","Overlap"),"#995000",12);
            alert.ToolTip=Warning(r);DockPanel.SetDock(alert,Dock.Right);left.Children.Add(alert);
        }
        var label=Caption(r.Label,"#122D47");label.ToolTip=r.Label;
        left.Children.Add(label);
        grid.Children.Add(left);
        var source=Caption(Chord.Display(r.Original),"#4D6279");source.Margin=new Thickness(0,0,6,0);source.ToolTip=Chord.Display(r.Original);
        Grid.SetColumn(source,1);grid.Children.Add(source);
        var custom=new DockPanel();
        var state=Caption(State(r),r.Changed || r.Stale || r.Phase==Phase.Invalid?"#A55700":r.Phase==Phase.Active?"#006B58":"#506C84",12);
        state.Margin=new Thickness(8,0,0,0);
        DockPanel.SetDock(state,Dock.Right);custom.Children.Add(state);
        var key=Caption(r.Target=="="?(r.Editable?T("更改按键","Change key"):r.Unknown?T("仅可重命名","Rename only"):"—"):r.Target=="OFF"?L("disabled"):Chord.Display(r.Target),
            r.Editable?"#005B9C":"#587389",13);
        key.FontWeight=FontWeights.SemiBold;key.ToolTip=key.Text;
        var badge=new Border{Background=Color(r.Editable?"#E7F5FE":"#F2F6FA"),CornerRadius=new CornerRadius(5),Padding=new Thickness(10,5,10,5),Child=key,HorizontalAlignment=HorizontalAlignment.Left};
        if(r.Phase==Phase.Inherited && !r.Changed)state.Text=L("active");
        custom.Children.Add(badge);Grid.SetColumn(custom,2);grid.Children.Add(custom);
        entry.Content=grid;
        AutomationProperties.SetName(entry,r.Label+" "+source.Text+" "+key.Text+" "+state.Text);
        entry.Click+=(s,e)=>Edit(r,entry);
        return entry;
    }
    internal void Edit(Row row,Button sender) {
        editing=row;returnTo=sender;
        Control<Grid>("Body").IsEnabled=false;
        Control<Grid>("Editor").Visibility=Visibility.Visible;
        Text("EditSource").Text=row.Source+"    /    "+State(row);
        Text("EditTitle").Text=row.Name;
        Text("Detail").Text=Description(row);
        Text("ChoiceLabel").Text=L("choose");
        Text("AliasLabel").Text=T("显示别名（可选）","Alias (optional)");
        Box("Alias").Text=row.Alias;
        AutomationProperties.SetName(Box("Alias"),Text("AliasLabel").Text);
        AutomationProperties.SetName(Combo("Choice"),L("choose"));
        Btn("Dismiss").Content=(row.Editable || row.Unknown)?L("cancel"):T("关闭","Close");
        Btn("Confirm").Content=T("暂存","Stage");Btn("Reset").Content=L("reset");
        Btn("Capture").Content=T("录入按键","Capture key");
        Text("EditHelp").Text=T("Esc 取消录入。可能有副作用的键请从列表选取。窗口无法阻止其他程序或独立 DLL 的轮询。","Esc cancels capture. Use the list for risky keys. Independent polling cannot be blocked.");
        bool can=row.Editable && !Data.Config.Invalid;
        Control<StackPanel>("Editable").Visibility=can?Visibility.Visible:Visibility.Collapsed;
        bool aliasOnly=row.Unknown && !Data.Config.Invalid;
        Control<StackPanel>("AliasPanel").Visibility=Btn("Confirm").Visibility=(can || aliasOnly)?Visibility.Visible:Visibility.Collapsed;
        if(aliasOnly) {
            Text("AliasLabel").Text=T("重命名（留空恢复编号）","Rename (clear to restore number)");
            AutomationProperties.SetName(Box("Alias"),Text("AliasLabel").Text);
            Text("EditHelp").Text=T("仅保存在按键管理器内，不修改来源模组。","Saved only in PalKeyManager. The source mod stays unchanged.");
        }
        Btn("Reset").Visibility=row.Id!="" && (can || row.Target!="=" || row.Alias!="")?Visibility.Visible:Visibility.Collapsed;
        refreshing=true;
        choices.Clear();choices.Add("=");if(!row.Blueprint)choices.Add("OFF");
        choices.AddRange(Chord.Keys.OrderBy(k=>k.Key).Select(k=>k.Value));
        if(row.ActionMap)choices.Remove("ESCAPE");
        Combo("Choice").ItemsSource=choices.Select(k=>k=="="?L("inherit"):k=="OFF"?L("disabled"):Chord.Display(k)).ToArray();
        Pick(row.Target);refreshing=false;Preview();
        if(can)Combo("Choice").Focus();else if(aliasOnly)Box("Alias").Focus();else Btn("Dismiss").Focus();
    }
    void Pick(string target){
        var parts=target.Split('+');
        Combo("Choice").SelectedIndex=Math.Max(0,choices.IndexOf(parts.Last()));
        Check("Ctrl").IsChecked=parts.Contains("CONTROL");
        Check("Shift").IsChecked=parts.Contains("SHIFT");
        Check("Alt").IsChecked=parts.Contains("ALT");
    }
    string Selected(){
        var selected=Combo("Choice").SelectedIndex;
        if(selected<=0)return "=";
        if(choices[selected]=="OFF")return "OFF";
        string value=(Check("Ctrl").IsChecked==true?"CONTROL+":"")+(Check("Alt").IsChecked==true?"ALT+":"")+
            (Check("Shift").IsChecked==true?"SHIFT+":"")+choices[selected];
        return value==editing.Original?"=":value;
    }
    void Preview(){
        if(editing==null || refreshing)return;
        foreach(string m in new[]{"Ctrl","Alt","Shift"})Check(m).IsEnabled=!editing.Simple && Combo("Choice").SelectedIndex>1;
        string old=editing.Target;
        if(editing.Editable)editing.Target=Selected();
        Data.Conflicts();
        Text("Warning").Text=Warning(editing);Text("Warning").ToolTip=Text("Warning").Text;
        if(editing.Planned.Contains("MOUSE_BUTTON") || editing.Planned.Contains("XBUTTON"))
            Text("Warning").Text=T("鼠标仅支持列表选择。可能同时触发游戏操作，尚未验证物理鼠标。","List selection only. Physical mouse unverified. Game actions can also fire.")+" "+Text("Warning").Text;
        editing.Target=old;
    }
    void EndEdit(bool redraw){
        StopCapture();editing=null;
        Control<Grid>("Editor").Visibility=Visibility.Collapsed;
        Control<Grid>("Body").IsEnabled=true;
        if(redraw){PopulateFilter();Draw();Btn(Dirty?"Apply":"KM").Focus();}
        else {Data.Conflicts();returnTo?.Focus();}
    }
    void Apply(){
        Data.Conflicts();
        bool remap=Data.Rows.Any(x=>x.Target!=x.Previous);
        var overlaps=Data.Rows.Where(x=>x.Target!=x.Previous && x.Risks.Count>0).Select(x=>x.Label+"   "+Warning(x)).ToArray();
        if(overlaps.Length>0){
            Ask(T("保留这些可能的重叠并应用？","Keep these potential overlaps and apply?")+"\n\n"+string.Join("\n",overlaps),()=>Save(remap));
            return;
        }
        Save(remap);
    }
    void Save(bool remap){
        try{
            var fresh=new Catalog(root,local,lang);
            foreach(var row in Data.Rows.Where(x=>x.Changed && (x.Target!="=" || x.Alias!=""))){
                if(!fresh.Rows.Any(x=>x.Identity==row.Identity && (x.Editable || (x.Unknown && row.Unknown && row.Target=="=")) && x.Hash==row.Hash && x.Original==row.Original))
                    throw new InvalidDataException(T("原始配置已变化。请先刷新。","Source changed. Refresh first."));
            }
            Data.Commit();
            Reload(false);
            Text("Status").Text=(remap?L("restart")+"   ·   ":"")+T("已保存到本模组","Saved in this mod");
        } catch(Exception e){Error(e.Message);}
    }
}
internal static class Program {
    [STAThread] public static int Main(){
        var args=Environment.GetCommandLineArgs();
        if(args.Length>1 && (args[1]=="--native-export" || args[1]=="--native-pipe")){
            try{
                string root=AppDomain.CurrentDomain.BaseDirectory;
                string local=Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
                if(args[1]=="--native-export")return args.Length==3?NativeData.Export(root,local,args[2]):2;
                return NativeData.Pipe(root,local,args);
            }
            catch(Exception){return 1;}
        }
        if(args.Length!=1)return 2;
        try{
            string root=AppDomain.CurrentDomain.BaseDirectory;
            var app=new Application();
            var ui=new Shell(root,Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData));
            return app.Run(ui.Window);
        }catch(Exception e){MessageBox.Show(e.Message,"PalKeyManager");return 1;}
    }
}
}
