using System;
using System.Linq;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Threading;

namespace PKM {
internal sealed partial class Shell {
    [StructLayout(LayoutKind.Sequential)]
    struct PadState {
        public uint Packet;
        public ushort Buttons;
        public byte LT,RT;
        public short LX,LY,RX,RY;
    }
    [DllImport("xinput1_4.dll",EntryPoint="XInputGetState")]
    [DefaultDllImportSearchPaths(DllImportSearchPath.System32)]
    static extern uint ReadPad(uint slot,out PadState state);
    ushort padWas=0xffff;
    bool padSupported=true;
    int probe;
    int cultureTicks;
    uint padSlot=4;
    void BeginCapture(){
        countdown=100;waitRelease=true;
        Btn("Capture").Focus();
        Btn("Confirm").IsEnabled=false;
        Btn("Capture").Content=T("松开后录入","Release to start");
        Text("Warning").Text=T("Esc 取消 · 10 秒超时","Esc cancels · 10 s timeout");
    }
    void StopCapture(){
        if(countdown==0)return;
        countdown=0;waitRelease=false;
        Btn("Confirm").IsEnabled=true;
        Btn("Capture").Content=T("录入按键","Capture key");
        Preview();
    }
    void OnKeyDown(object sender,KeyEventArgs e) {
        if(Asking){
            if(e.Key==Key.Escape){e.Handled=true;Answer(false);}
            return;
        }
        if(countdown>0) {
            if(e.Key==Key.System && e.SystemKey==Key.F4){StopCapture();return;}
            e.Handled=true;
            if(e.Key==Key.Escape){StopCapture();return;}
            if(e.IsRepeat || waitRelease)return;
            var chord=Chord.Capture(e);
            if(chord==null){
                Text("Warning").Text=T("请再按一个支持的主键，或按 Esc 取消。","Press a supported key or Esc.");
                return;
            }
            Pick(chord);StopCapture();return;
        }
        if(e.Key==Key.Escape && editing!=null && !Combo("Choice").IsDropDownOpen) {
            EndEdit(false);e.Handled=true;
        }
    }
    void Tick(){
        if(!Window.IsActive)return;
        if(!Asking && lang==null && editing==null && ++cultureTicks>=30) {
            cultureTicks=0;
            try {
                string path=System.IO.Path.Combine(root,"culture.txt");
                if(System.IO.File.Exists(path)){
                    string next=System.IO.File.ReadAllText(path).Trim();
                    if((next=="zh-Hans" || next=="en") && next!=Data.Language) Reload(true);
                }
            } catch(System.IO.IOException) { }
        }
        if(countdown>0){
            if(countdown==1)StopCapture();
            else {
                countdown--;
                if(waitRelease && Mouse.LeftButton==MouseButtonState.Released &&
                    !Keyboard.IsKeyDown(Key.Space) && !Keyboard.IsKeyDown(Key.Return) && (padWas&0x1000)==0)waitRelease=false;
                if(!waitRelease)Btn("Capture").Content=T("按下新键 ","Press key ")+(countdown+9)/10+" s";
            }
        }
        if(!padSupported)return;
        try{
            if(padSlot==4){
                padWas=0;
                if(++probe%10!=1)return;
                for(uint i=0;i<4;i++)if(ReadPad(i,out PadState first)==0){padSlot=i;padWas=first.Buttons;break;}
                return;
            }
            if(ReadPad(padSlot,out var state)!=0){padSlot=4;padWas=0;StopCapture();return;}
            var pressed=(ushort)(state.Buttons&~padWas);
            padWas=state.Buttons;
            if(pressed!=0)Navigate(pressed);
        }catch(DllNotFoundException){padSupported=false;padWas=0;}
        catch(EntryPointNotFoundException){padSupported=false;padWas=0;}
    }
    internal void Navigate(int pressed){
        bool a=(pressed&0x1000)!=0,b=(pressed&0x2000)!=0;
        if(Asking){
            if(b)Answer(false);
            else if(a)Answer(Btn("PromptOK").IsKeyboardFocused);
            else if((pressed&4)!=0)Btn("PromptBack").Focus();
            else if((pressed&8)!=0 && proceed!=null)Btn("PromptOK").Focus();
            else if((pressed&1)!=0)Control<ScrollViewer>("PromptScroll").LineUp();
            else if((pressed&2)!=0)Control<ScrollViewer>("PromptScroll").LineDown();
            return;
        }
        if(countdown>0){if(a||b)StopCapture();return;}
        var ctrl=Keyboard.FocusedElement as FrameworkElement;
        if(b){
            if(ctrl is ComboBox list && list.IsDropDownOpen){list.IsDropDownOpen=false;return;}
            if(editing!=null)EndEdit(false);
            else if(Box("Search").Text!="")Box("Search").Clear();
            else Btn("KM").Focus();
            return;
        }
        if(editing==null && (pressed&0x300)!=0){Switch((pressed&0x200)!=0);Btn(pad?"GP":"KM").Focus();return;}
        if(ctrl is ComboBox cb && (pressed&12)!=0){
            cb.SelectedIndex=Math.Max(0,Math.Min(cb.Items.Count-1,cb.SelectedIndex+((pressed&8)!=0?1:-1)));
            return;
        }
        if(a && ctrl is Button button && button.IsEnabled){
            button.RaiseEvent(new RoutedEventArgs(Button.ClickEvent,button));return;
        }
        if(a && ctrl is CheckBox box && box.IsEnabled){
            box.IsChecked=box.IsChecked!=true;
            box.RaiseEvent(new RoutedEventArgs(CheckBox.ClickEvent,box));return;
        }
        if(a && ctrl is ComboBox){Navigate(8);return;}
        if((pressed&15)!=0) {
            if(ctrl==null || ctrl==Window){Btn(editing==null?"KM":"Dismiss").Focus();return;}
            var request=new TraversalRequest((pressed&5)!=0?FocusNavigationDirection.Previous:FocusNavigationDirection.Next);
            ctrl.MoveFocus(request);
            (Keyboard.FocusedElement as FrameworkElement)?.BringIntoView();
        }
    }
}
}
