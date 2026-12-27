unit CommandSearch;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses Classes, SysUtils, Forms, Controls, StdCtrls, ExtCtrls, Menus;
type TCommandSearchForm=class(TForm)
  private
    FCommands:TStringList;
    FRun:TButton;
    FStatus:TLabel;
    procedure Filter(Sender:TObject);
    procedure Accept(Sender:TObject);
    procedure SearchKey(Sender:TObject; var Key:Word; Shift:TShiftState);
  public
    Search:TEdit;
    Matches:TListBox;
    constructor Create(AOwner:TComponent); override;
    destructor Destroy; override;
    procedure Load(MainMenu:TMainMenu);
    function SelectedCommand:TMenuItem;
    function Choose(const Title:string; Entries:TStrings; Current:Integer):Integer;
  end;
implementation
uses UITheme, LCLType, LCLProc, Math, LazUTF8, Graphics;
constructor TCommandSearchForm.Create(AOwner:TComponent);
var Footer:TPanel; B:TButton;
begin
  inherited CreateNew(AOwner); Caption:='Find a command'; Position:=poOwnerFormCenter; PopupMode:=pmAuto;
  ClientWidth:=660; ClientHeight:=470; Constraints.MinWidth:=450; Constraints.MinHeight:=300;
  FCommands:=TStringList.Create;
  Search:=TEdit.Create(Self); Search.Parent:=Self; Search.Align:=alTop; Search.BorderSpacing.Around:=12;
  Search.TextHint:='Search actions, menus, shortcuts or LaTeX commands';
  Search.OnChange:=@Filter; Search.OnKeyDown:=@SearchKey;
  Footer:=TPanel.Create(Self); Footer.Parent:=Self; Footer.Align:=alBottom; Footer.Height:=46; Footer.BevelOuter:=bvNone;
  FRun:=TButton.Create(Self); FRun.Parent:=Footer; FRun.Align:=alRight; FRun.BorderSpacing.Around:=6; FRun.Width:=100;
  FRun.Name:='RunCommand'; FRun.Caption:='Run'; FRun.Default:=True; FRun.OnClick:=@Accept;
  B:=TButton.Create(Self); B.Parent:=Footer; B.Align:=alRight; B.BorderSpacing.Around:=6; B.Width:=100;
  B.Caption:='Cancel'; B.Cancel:=True; B.ModalResult:=mrCancel;
  FStatus:=TLabel.Create(Self); FStatus.Parent:=Footer; FStatus.AutoSize:=False; FStatus.Layout:=tlCenter;
  FStatus.Align:=alClient; FStatus.BorderSpacing.Left:=12;
  Matches:=TListBox.Create(Self); Matches.Parent:=Self; Matches.Align:=alClient; Matches.BorderSpacing.Around:=12;
  Matches.OnDblClick:=@Accept; Matches.OnKeyDown:=@SearchKey; ActiveControl:=Search; ApplyTheme(Self);
end;
destructor TCommandSearchForm.Destroy;
begin FCommands.Free; inherited; end;
procedure TCommandSearchForm.Load(MainMenu:TMainMenu);
  procedure Scan(Item:TMenuItem; const Path:string; Enabled:Boolean);
  var I:Integer; Title,Full:string;
  begin
    if not Item.Visible or (Item.Caption='-') or (Item.Name='FindCommandMenu') then Exit;
    Enabled:=Enabled and Item.Enabled;
    Title:=StringReplace(Item.Caption,'&','',[rfReplaceAll]); Full:=Path;
    if Full<>'' then Full:=Full+'  ›  '; Full:=Full+Title;
    if (Item.Count=0) and Assigned(Item.OnClick) and Enabled then begin
      if (Copy(Item.Hint,1,1)='\') and (Title<>Item.Hint) then Full:=Full+'    '+Item.Hint;
      if Item.ShortCut<>0 then Full:=Full+'    '+ShortCutToText(Item.ShortCut);
      FCommands.AddObject(Full,Item);
    end;
    for I:=0 to Item.Count-1 do Scan(Item.Items[I],Full,Enabled);
  end;
var I:Integer;
begin
  FCommands.Clear;
  for I:=0 to MainMenu.Items.Count-1 do Scan(MainMenu.Items[I],'',True);
  Filter(nil);
end;
procedure TCommandSearchForm.Filter(Sender:TObject);
var I,Best,Score:Integer; Query,Title:string; Terms:TStringArray; Item:TMenuItem; Seen:TStringList;
  function AllTerms(const Key:string):Boolean;
  var Term:string;
  begin
    for Term in Terms do if (Term<>'') and (Pos(Term,Key)=0) then Exit(False);
    Result:=True;
  end;
begin
  Query:=Trim(Search.Text); Terms:=UTF8LowerCase(Query).Split([' ',#9]);
  Best:=0; Seen:=TStringList.Create; Matches.Items.BeginUpdate;
  try
    Seen.CaseSensitive:=True; Seen.UseLocale:=False; Seen.Sorted:=True;
    ClearListBox(Matches);
    for I:=0 to FCommands.Count-1 do begin
      if (Query<>'') and not AllTerms(UTF8LowerCase(FCommands[I])) then Continue;
      Item:=TMenuItem(FCommands.Objects[I]); Score:=0;
      if (Item<>nil) and (Item.Hint<>'') and (Item.Hint[1] in ['\','@','^','_']) then begin
        if Seen.IndexOf(Item.Hint)>=0 then Continue;
        Seen.Add(Item.Hint);
      end;
      if Query<>'' then begin
        if Item=nil then Title:=FCommands[I] else Title:=StringReplace(Item.Caption,'&','',[rfReplaceAll]);
        if (Title=Query) or ((Item<>nil) and (Item.Hint=Query)) then Score:=3
        else if SameText(Title,Query) then Score:=2
        else if Pos(Terms[0],UTF8LowerCase(Title))=1 then Score:=1;
      end;
      if Score>Best then begin Best:=Score; Matches.Items.InsertObject(0,FCommands[I],Item); end
      else Matches.Items.AddObject(FCommands[I],Item);
    end;
    FRun.Enabled:=Matches.Count>0;
    if FRun.Enabled then begin
      Matches.ItemIndex:=0;
      FStatus.Caption:='↑ ↓  Select     Enter  '+FRun.Caption;
    end else begin
      Matches.ItemIndex:=-1; FStatus.Caption:='No matches';
    end;
  finally Matches.Items.EndUpdate; Seen.Free; end;
end;
function TCommandSearchForm.SelectedCommand:TMenuItem;
var Index:Integer;
begin
  Result:=nil; Index:=Matches.ItemIndex;
  if (Index>=0) and (Index<Matches.Items.Count) then Result:=TMenuItem(Matches.Items.Objects[Index]);
end;
procedure TCommandSearchForm.Accept(Sender:TObject);
begin if Matches.ItemIndex>=0 then ModalResult:=mrOK; end;
function TCommandSearchForm.Choose(const Title:string; Entries:TStrings; Current:Integer):Integer;
begin
  Result:=-1; Caption:=Title; FRun.Caption:='Choose'; Search.TextHint:='Search by name, number or text';
  FCommands.Assign(Entries); FCommands.CaseSensitive:=True; FCommands.UseLocale:=False;
  Filter(nil);
  if (Current>=0) and (Current<Matches.Count) then Matches.ItemIndex:=Current;
  if (ShowModal=mrOK) and (Matches.ItemIndex>=0) then
    Result:=FCommands.IndexOf(Matches.Items[Matches.ItemIndex]);
end;
procedure TCommandSearchForm.SearchKey(Sender:TObject; var Key:Word; Shift:TShiftState);
begin
  if Key=VK_RETURN then begin Accept(nil); Key:=0; end
  else if (Sender=Search) and (Key in [VK_UP,VK_DOWN]) and (Matches.Count>0) then begin
    if Key=VK_UP then Matches.ItemIndex:=Max(0,Matches.ItemIndex-1)
    else Matches.ItemIndex:=Min(Matches.Count-1,Matches.ItemIndex+1);
    Key:=0;
  end;
end;
end.
