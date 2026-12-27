unit ShortcutsForm;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses Classes, SysUtils, Forms, Controls, StdCtrls, ExtCtrls, Menus, FGL;
type
  TShortcutBinding=class
    Item:TMenuItem;
    Path:string;
    Key,DefaultKey:TShortCut;
    function Description:string;
  end;
  TShortcutsForm=class(TForm)
  private
    FCommands:specialize TFPGObjectList<TShortcutBinding>;
    FAssign,FClear:TButton;
    FHotkey:TShortCut;
    function Current:TShortcutBinding;
    procedure Filter(Sender:TObject);
    procedure Selected(Sender:TObject);
    procedure CaptureKey(Sender:TObject; var Key:Word; Shift:TShiftState);
    procedure Action(Sender:TObject);
  public
    Items:TListBox;
    Hotkey,Search:TEdit;
    constructor Create(AOwner:TComponent); override;
    destructor Destroy; override;
    procedure Load(MainMenu:TMainMenu);
  end;
procedure LoadEditorShortcuts(Menu:TMainMenu);
function EditorShortcutCommand(Root:TMenuItem; Key:TShortCut):TMenuItem;
implementation
uses IniFiles, LCLType, LCLProc, Dialogs, UITheme, LazUTF8;
var DefaultKeys:specialize TFPGMap<string,TShortCut>;
function TShortcutBinding.Description:string;
begin Result:=Path+'    '+ShortCutToText(Key); end;
function ActionPath(Item:TMenuItem):string;
begin
  Result:=StringReplace(StringReplace(Item.Caption,'&','',[rfReplaceAll]),'=','_',[rfReplaceAll]);
  if (Item.Parent<>nil) and (Item.Parent.Parent<>nil) then Result:=ActionPath(Item.Parent)+' / '+Result;
end;
function PreviousShortcut(Item:TMenuItem; const Path:string):string;
const Equation='Tools / Equation / ';
var Group,Title:string;
begin
  Result:='';
  if Item.Hint='@citation' then Exit('Insert / Cross-references / Choose reference and type…');
  if (Item.Parent=nil) or (Copy(Path,1,Length(Equation))<>Equation) then Exit;
  Group:=Item.Parent.Caption; Title:=Item.Caption;
  case Group of
    'Greek letters','Operators and relations','Functions and limits':Group:='Symbols';
    'Structure','Rows and columns':begin
      Group:='Structures';
      case Item.Hint of
        '\ ':Exit(Equation+'Structure / \');
        '\,':Title:='Thin space'; '\:':Title:='Medium space'; '\;':Title:='Thick space';
        '\quad':Title:='Quad space'; '\qquad':Title:='Double quad space';
        else if Item.Hint='\'+Title then Group:='Accents';
      end;
    end;
    'Display style':Group:='Layout';
    'Math fonts','Commands','Environments':;
    else Exit;
  end;
  Result:=Equation+'Equation tools / '+Group+' / '+StringReplace(Title,'=','_',[rfReplaceAll]);
end;
procedure LoadEditorShortcuts(Menu:TMainMenu);
var Ini:TIniFile; HasBindings:Boolean;
  procedure Visit(Item:TMenuItem);
  var I:Integer; Key,OldKey:string;
  begin
    if Assigned(Item.OnClick) and (Item.Count=0) then begin
      Key:=ActionPath(Item);
      if DefaultKeys.IndexOf(Key)<0 then DefaultKeys.Add(Key,Item.ShortCut);
      Item.ShortCut:=DefaultKeys[Key];
      if HasBindings then begin
        OldKey:=PreviousShortcut(Item,Key);
        if OldKey<>'' then Item.ShortCut:=Ini.ReadInteger('Shortcuts',OldKey,Item.ShortCut);
        Item.ShortCut:=Ini.ReadInteger('Shortcuts',Key,Item.ShortCut);
      end;
    end;
    for I:=0 to Item.Count-1 do Visit(Item.Items[I]);
  end;
begin
  if DefaultKeys=nil then begin
    DefaultKeys:=specialize TFPGMap<string,TShortCut>.Create;
    DefaultKeys.Sorted:=True;
  end;
  Ini:=TIniFile.Create(GetAppConfigFile(False),[ifoCaseSensitive]);
  try HasBindings:=Ini.SectionExists('Shortcuts'); Visit(Menu.Items); finally Ini.Free; end;
end;
function EditorShortcutCommand(Root:TMenuItem; Key:TShortCut):TMenuItem;
var I:Integer;
begin
  Result:=nil; if (Key=0) or not Root.Enabled then Exit;
  if (Root.ShortCut=Key) and Assigned(Root.OnClick) and (Root.Count=0) then Exit(Root);
  for I:=0 to Root.Count-1 do begin Result:=EditorShortcutCommand(Root.Items[I],Key); if Result<>nil then Exit; end;
end;
constructor TShortcutsForm.Create(AOwner:TComponent);
var Footer,Fields:TPanel; B:TButton; I:Integer; L:TLabel;
begin
  inherited CreateNew(AOwner); Caption:='Keyboard shortcuts'; Position:=poOwnerFormCenter; ClientWidth:=780; ClientHeight:=550;
  FCommands:=specialize TFPGObjectList<TShortcutBinding>.Create(True);
  Search:=TEdit.Create(Self); Search.Parent:=Self; Search.Align:=alTop; Search.BorderSpacing.Around:=8;
  Search.TextHint:='Find a command or shortcut';
  Footer:=TPanel.Create(Self); Footer.Parent:=Self; Footer.Align:=alBottom; Footer.Height:=44; Footer.BevelOuter:=bvNone;
  for I:=0 to 3 do begin B:=TButton.Create(Self); B.Parent:=Footer; B.SetBounds(8+I*190,5,180,32); B.Tag:=I; B.OnClick:=@Action;
    case I of
      0:begin B.Caption:='Assign'; FAssign:=B; end;
      1:begin B.Caption:='Clear'; FClear:=B; end;
      2:B.Caption:='Restore defaults';
      3:B.Caption:='Apply';
    end;
  end;
  Fields:=TPanel.Create(Self); Fields.Parent:=Self; Fields.Align:=alBottom; Fields.Height:=70; Fields.BevelOuter:=bvNone;
  L:=TLabel.Create(Self); L.Parent:=Fields; L.Caption:='Select a command, then press its new shortcut here'; L.SetBounds(8,4,750,22);
  Hotkey:=TEdit.Create(Self); Hotkey.Parent:=Fields; Hotkey.SetBounds(8,30,500,30); Hotkey.ReadOnly:=True; Hotkey.OnKeyDown:=@CaptureKey;
  Items:=TListBox.Create(Self); Items.Parent:=Self; Items.Align:=alClient; Items.OnClick:=@Selected;
  Search.OnChange:=@Filter; ActiveControl:=Search;
  {$IFDEF LCLgtk3}Items.Style:=lbOwnerDrawFixed; Items.ItemHeight:=24;{$ENDIF}
  ApplyTheme(Self);
end;
destructor TShortcutsForm.Destroy;
begin FCommands.Free; inherited; end;
procedure TShortcutsForm.Load(MainMenu:TMainMenu);
  procedure Visit(Item:TMenuItem);
  var I:Integer; Binding:TShortcutBinding;
  begin
    if not Item.Visible then Exit;
    if Assigned(Item.OnClick) and (Item.Count=0) then begin
      Binding:=TShortcutBinding.Create; FCommands.Add(Binding);
      Binding.Item:=Item; Binding.Path:=ActionPath(Item); Binding.Key:=Item.ShortCut;
      if (DefaultKeys<>nil) and DefaultKeys.Find(Binding.Path,I) then Binding.DefaultKey:=DefaultKeys.Data[I]
      else Binding.DefaultKey:=Binding.Key;
    end;
    for I:=0 to Item.Count-1 do Visit(Item.Items[I]);
  end;
begin
  ClearListBox(Items); FCommands.Clear; Visit(MainMenu.Items); Filter(nil);
end;
function TShortcutsForm.Current:TShortcutBinding;
begin
  if Items.ItemIndex<0 then Exit(nil);
  Result:=TShortcutBinding(Items.Items.Objects[Items.ItemIndex]);
end;
procedure TShortcutsForm.Filter(Sender:TObject);
var Binding,Keep:TShortcutBinding; Query,LabelText:string; Index:Integer;
begin
  Keep:=Current; Query:=UTF8LowerCase(Trim(Search.Text)); Index:=0;
  Items.Items.BeginUpdate;
  try
    ClearListBox(Items);
    for Binding in FCommands do begin
      LabelText:=Binding.Description;
      if (Query<>'') and (Pos(Query,UTF8LowerCase(LabelText))=0) then Continue;
      if Binding=Keep then Index:=Items.Count;
      Items.Items.AddObject(LabelText,Binding);
    end;
    if Items.Count>0 then Items.ItemIndex:=Index;
  finally Items.Items.EndUpdate; end;
  Selected(nil);
end;
procedure TShortcutsForm.Selected(Sender:TObject);
var Binding:TShortcutBinding;
begin
  Binding:=Current; Hotkey.Enabled:=Binding<>nil; FAssign.Enabled:=Hotkey.Enabled;
  if Binding=nil then FHotkey:=0 else FHotkey:=Binding.Key;
  FClear.Enabled:=FHotkey<>0; Hotkey.Text:=ShortCutToText(FHotkey);
end;
procedure TShortcutsForm.CaptureKey(Sender:TObject; var Key:Word; Shift:TShiftState);
begin
  if Key in [VK_SHIFT,VK_CONTROL,VK_MENU] then Exit;
  if (Key in [VK_DELETE,VK_BACK]) and (Shift=[]) then FHotkey:=0 else FHotkey:=ShortCut(Key,Shift);
  Hotkey.Text:=ShortCutToText(FHotkey); Key:=0;
end;
procedure TShortcutsForm.Action(Sender:TObject);
var Binding,Other:TShortcutBinding; Ini:TMemIniFile; OldKey:string;
begin
  Binding:=Current;
  case TComponent(Sender).Tag of
    0,1:begin
      if Binding=nil then Exit; if TComponent(Sender).Tag=1 then FHotkey:=0;
      if FHotkey<>0 then for Other in FCommands do if (Other<>Binding) and (Other.Key=FHotkey) then begin
        MessageDlg('This shortcut belongs to '+Other.Path+'. Clear it first.',mtInformation,[mbOK],0); Exit;
      end;
      Binding.Key:=FHotkey; Filter(nil);
    end;
    2:begin
      for Other in FCommands do Other.Key:=Other.DefaultKey;
      Filter(nil);
    end;
    3:begin
      ForceDirectories(GetAppConfigDir(False)); Ini:=TMemIniFile.Create(GetAppConfigFile(False),[ifoCaseSensitive]);
      try
        for Other in FCommands do begin
          OldKey:=PreviousShortcut(Other.Item,Other.Path);
          if OldKey<>'' then Ini.DeleteKey('Shortcuts',OldKey);
          if Other.Key=Other.DefaultKey then Ini.DeleteKey('Shortcuts',Other.Path)
          else Ini.WriteInteger('Shortcuts',Other.Path,Other.Key);
        end;
        Ini.UpdateFile;
      finally Ini.Free; end;
      for Other in FCommands do Other.Item.ShortCut:=Other.Key;
      ModalResult:=mrOK;
    end;
  end;
end;
finalization
  DefaultKeys.Free;
end.
