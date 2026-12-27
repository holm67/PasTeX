unit DocumentSearch;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses Classes, SysUtils, Controls, StdCtrls, ExtCtrls, SynEdit, SourceRanges;
type
  TFindAction=(faFind,faShowReplace,faNext,faPrevious,faUpdate,faReplace,faReplaceAll,faClose);
  TPrepareReplacement=function(const Query,Replacement,Edited:string; First,Limit:Integer;
    Options:TSourceSearchOptions):Boolean of object;
  TSearchDocument=record
    PrepareAll:TPrepareReplacement;
    Editor:TSynEdit;
    Text,Scope:string;
    First,Limit,Anchor,Focus:Integer;
    ReadOnly:Boolean;
  end;
  TSearchRead=procedure(var Doc:TSearchDocument) of object;
  TSearchApply=procedure(const Doc:TSearchDocument; Changed:Boolean) of object;
  TDocumentSearch=class(TPanel)
  private
    FQuery,FValue:TEdit;
    FCase,FWords:TCheckBox;
    FExpand,FNext,FPrevious,FReplace,FAll,FClose:TButton;
    FCount:TLabel;
    FTimer:TTimer;
    FUpdating:Boolean;
    FRawFirst,FRawAfter,FShownFirst,FShownAfter:Integer;
    FEditor:TSynEdit;
    procedure Changed(Sender:TObject);
    procedure Clicked(Sender:TObject);
    procedure UpdateQuery(Sender:TObject);
    procedure Arrange(Sender:TObject);
    procedure Toggle(Sender:TObject);
    procedure ReadDocument(out Doc:TSearchDocument);
    procedure WriteDocument(const Doc:TSearchDocument; ChangedText:Boolean);
  public
    OnRead:TSearchRead;
    OnApply:TSearchApply;
    OnReturn:TNotifyEvent;
    constructor Create(AOwner:TComponent); override;
    function EditingField:Boolean;
    procedure Run(AAction:TFindAction);
    function HandleKey(var Key:Word; Shift:TShiftState):Boolean;
    property Editor:TSynEdit read FEditor write FEditor;
  end;
implementation
uses Math, Forms, Graphics, LCLType, UnicodeEdits, SourceSelectionMarkup, UITheme;
constructor TDocumentSearch.Create(AOwner:TComponent);
  function Field(const ID,Prompt:string):TEdit;
  begin
    Result:=TUnicodeEdit.Create(Self); Result.Parent:=Self; Result.Name:=ID;
    Result.Text:=''; Result.TextHint:=Prompt; Result.Hint:=Prompt; Result.ShowHint:=True;
  end;
  function Button(const ID,Title,Tip:string; AAction:TFindAction):TButton;
  begin
    Result:=TButton.Create(Self); Result.Parent:=Self; Result.Name:=ID; Result.Tag:=Ord(AAction);
    Result.Caption:=Title; Result.Hint:=Tip; Result.ShowHint:=True; Result.OnClick:=@Clicked;
  end;
  function Check(const ID,Title:string):TCheckBox;
  begin
    Result:=TCheckBox.Create(Self); Result.Parent:=Self; Result.Name:=ID;
    Result.Caption:=Title; Result.OnChange:=@Changed;
  end;
begin
  inherited Create(AOwner);
  Visible:=False; Name:='DocumentFindBar'; BevelOuter:=bvNone; Caption:='';
  Top:=High(SmallInt); Align:=alTop;
  FQuery:=Field('FindText','Find in document'); FQuery.OnChange:=@Changed;
  FValue:=Field('ReplaceText','Replace with');
  FExpand:=Button('ToggleReplace','+','Show replacement options',faShowReplace); FExpand.OnClick:=@Toggle;
  FPrevious:=Button('PreviousMatch','Previous','Previous match (Shift+F3)',faPrevious);
  FNext:=Button('NextMatch','Next','Next match (F3)',faNext);
  FCase:=Check('MatchCase','Match case'); FWords:=Check('WholeWords','Whole words');
  FReplace:=Button('ReplaceMatch','Replace','Replace the selected match',faReplace);
  FAll:=Button('ReplaceAll','Replace all','Replace all matches',faReplaceAll);
  FClose:=Button('CloseFind','×','Close (Esc)',faClose);
  FCount:=TLabel.Create(Self); FCount.Parent:=Self; FCount.AutoSize:=False;
  FCount.Layout:=tlCenter; FCount.Alignment:=taCenter; FCount.Caption:='';
  FTimer:=TTimer.Create(Self); FTimer.Enabled:=False; FTimer.Interval:=140; FTimer.OnTimer:=@UpdateQuery;
  FValue.Visible:=False; FAll.Visible:=False; FReplace.Visible:=False;
  Parent:=TWinControl(AOwner); OnResize:=@Arrange; Arrange(Self); ApplyTheme(Self);
end;

procedure TDocumentSearch.Arrange(Sender:TObject);
var H,X,Y,W,Gap,PreviousWidth,NextWidth,CountWidth,Checks:Integer; Stacked:Boolean;
  procedure Place(Control:TControl; AWidth:Integer);
  begin Control.SetBounds(X,Y,AWidth,H); Inc(X,AWidth+Gap); end;
begin
  Gap:=Scale96ToFont(4); H:=Max(FQuery.Height,Scale96ToFont(29));
  X:=Gap; Y:=Gap; PreviousWidth:=Scale96ToFont(80); NextWidth:=Scale96ToFont(60);
  CountWidth:=Scale96ToFont(104);
  Checks:=FCase.Width+FWords.Width+2*Gap;
  W:=ClientWidth-2*H-PreviousWidth-NextWidth-CountWidth-7*Gap;
  Stacked:=W-Checks<Scale96ToFont(150);
  if not Stacked then Dec(W,Checks);
  W:=Max(1,W);
  Place(FExpand,H); Place(FQuery,W); Place(FCount,CountWidth); Place(FPrevious,PreviousWidth);
  Place(FNext,NextWidth); FClose.SetBounds(ClientWidth-H-Gap,Y,H,H);
  if Stacked then begin X:=FQuery.Left; Inc(Y,H+Gap); end;
  Place(FCase,FCase.Width); Place(FWords,FWords.Width);
  if FValue.Visible then begin
    Inc(Y,H+Gap); X:=FQuery.Left;
    Place(FValue,W); Place(FReplace,PreviousWidth); Place(FAll,CountWidth);
  end;
  if Height<>Y+H+Gap then Height:=Y+H+Gap;
end;

procedure TDocumentSearch.Toggle(Sender:TObject);
begin
  FValue.Visible:=not FValue.Visible;
  FAll.Visible:=FValue.Visible; FReplace.Visible:=FValue.Visible;
  if FValue.Visible then begin FExpand.Caption:='−'; FExpand.Hint:='Hide replacement options'; end
  else begin FExpand.Caption:='+'; FExpand.Hint:='Show replacement options'; end;
  Arrange(Self);
end;

procedure TDocumentSearch.Changed(Sender:TObject);
begin
  if FUpdating or not Visible then Exit;
  FTimer.Enabled:=False; FTimer.Enabled:=True;
end;

procedure TDocumentSearch.Clicked(Sender:TObject);
begin Run(TFindAction(TControl(Sender).Tag)); end;

procedure TDocumentSearch.UpdateQuery(Sender:TObject);
begin Run(faUpdate); end;

procedure TDocumentSearch.ReadDocument(out Doc:TSearchDocument);
begin
  Doc:=Default(TSearchDocument); Doc.Editor:=FEditor;
  if Assigned(OnRead) then OnRead(Doc);
  if Doc.Editor=nil then Exit;
  Doc.Text:=Doc.Editor.Text; Doc.Limit:=Length(Doc.Text);
  Doc.ReadOnly:=Doc.Editor.ReadOnly;
  ReadEditorSelection(Doc.Editor,Doc.Anchor,Doc.Focus);
end;

procedure TDocumentSearch.WriteDocument(const Doc:TSearchDocument; ChangedText:Boolean);
begin
  if Doc.Editor<>nil then begin
    if ChangedText then ReplaceEditorText(Doc.Editor,Doc.Editor.Text,Doc.Text,Doc.Anchor,Doc.Focus)
    else SetEditorSelection(Doc.Editor,Doc.Text,Doc.Anchor,Doc.Focus);
    Doc.Editor.EnsureCursorPosVisible;
  end;
  if Assigned(OnApply) then OnApply(Doc,ChangedText);
end;

procedure TDocumentSearch.Run(AAction:TFindAction);
var Doc:TSearchDocument; Matches:TSourceMatches; Flags:TSourceSearchOptions;
    Start,Stop,Origin:Integer; Query,Replacement:string; Focus:TWinControl;
  procedure Buttons(AEnable:Boolean);
  begin
    FPrevious.Enabled:=AEnable; FNext.Enabled:=AEnable;
    FReplace.Enabled:=AEnable and not Doc.ReadOnly; FAll.Enabled:=FReplace.Enabled;
  end;
begin
  FTimer.Enabled:=False;
  if FUpdating or ((AAction=faUpdate) and not Visible) then Exit;
  if AAction=faClose then begin
    FRawAfter:=0; Hide;
    if Assigned(OnReturn) then OnReturn(Self) else if (FEditor<>nil) and FEditor.CanFocus then FEditor.SetFocus;
    Exit;
  end;
  FUpdating:=True;
  try
    ReadDocument(Doc);
    if Doc.Scope='' then Doc.Scope:='Find in source';
    if FQuery.TextHint<>Doc.Scope then begin FQuery.TextHint:=Doc.Scope; FQuery.Hint:=Doc.Scope; end;
    Start:=Min(Doc.Anchor,Doc.Focus); Stop:=Max(Doc.Anchor,Doc.Focus);
    { The visual selection can include a surrounding command or table cell.
      Advance and replace using the matched bytes, never the larger wrapper. }
    if (FRawAfter>FRawFirst) and (Start=FShownFirst) and (Stop=FShownAfter) and
       (Start<=FRawFirst) and (Stop>=FRawAfter) then begin
      Start:=FRawFirst; Stop:=FRawAfter;
    end;
    FRawAfter:=0;
    if AAction in [faFind,faShowReplace] then begin
      if (Start<Stop) and (Stop-Start<512) and not EditingField then begin
        Query:=Copy(Doc.Text,Start+1,Stop-Start);
        if (Pos(#10,Query)=0) and (Pos(#13,Query)=0) then FQuery.Text:=Query;
      end;
      if FValue.Visible<>(AAction=faShowReplace) then Toggle(Self);
      Show; Arrange(Self); FQuery.SetFocus; FQuery.SelectAll;
      AAction:=faUpdate;
    end;
    Query:=FQuery.Text;
    if Query='' then begin
      Buttons(False); FCount.Caption:='';
      if not Visible then begin Show; Arrange(Self); FQuery.SetFocus; end;
      Exit;
    end;
    Flags:=[]; Origin:=Start; Replacement:=FValue.Text;
    if FCase.Checked then Include(Flags,soMatchCase);
    if FWords.Checked then Include(Flags,soWholeWords);
    case AAction of
      faPrevious:Include(Flags,soPrevious);
      faNext:Origin:=Stop;
      faReplaceAll:if not Doc.ReadOnly then Include(Flags,soReplaceAll);
    end;
    Matches:=SearchSource(Doc.Text,Query,Replacement,Doc.First,Doc.Limit,Origin,Flags);
    FCount.ShowHint:=False; Buttons(Matches.Count>0);
    if Matches.Count=0 then begin FCount.Caption:='No matches'; Exit; end;
    Focus:=GetParentForm(Self).ActiveControl;
    if (Focus<>nil) and not ContainsControl(Focus) then Focus:=nil;
    try
      if soReplaceAll in Flags then begin
        FCount.Caption:=Format('Replaced %d',[Matches.Count]);
        if Matches.Edited=Doc.Text then Exit;
        if Assigned(Doc.PrepareAll) and not Doc.PrepareAll(Query,Replacement,Matches.Edited,Doc.First,Doc.Limit,Flags) then begin
          FCount.Caption:='File boundary';
          FCount.Hint:='Use Replace inside each file to preserve the input commands.'; FCount.ShowHint:=True; Exit;
        end;
        Doc.Text:=Matches.Edited; Doc.Anchor:=Matches.First; Doc.Focus:=Matches.First+Length(Replacement);
        WriteDocument(Doc,True); Exit;
      end;
      if (AAction=faReplace) and not Doc.ReadOnly and (Start=Matches.First) and (Stop=Matches.After) then begin
        Doc.Text:=ReplaceSourceRange(Doc.Text,Start,Stop,Replacement);
        Doc.Anchor:=Start+Length(Replacement); Doc.Focus:=Doc.Anchor; WriteDocument(Doc,True);
        ReadDocument(Doc);
        Matches:=SearchSource(Doc.Text,Query,'',Doc.First,Doc.Limit,Doc.Focus,Flags);
        if Matches.Count=0 then begin Buttons(False); FCount.Caption:='Replaced 1'; Exit; end;
      end;
      FCount.Caption:=Format('%d of %d',[Matches.Index,Matches.Count]);
      Doc.Anchor:=Matches.First; Doc.Focus:=Matches.After; WriteDocument(Doc,False);
      if Doc.Editor=nil then begin
        ReadDocument(Doc);
        FRawFirst:=Matches.First; FRawAfter:=Matches.After;
        FShownFirst:=Min(Doc.Anchor,Doc.Focus); FShownAfter:=Max(Doc.Anchor,Doc.Focus);
      end;
    finally
      if (Focus<>nil) and Focus.CanFocus then Focus.SetFocus;
    end;
  finally FUpdating:=False; end;
end;
function TDocumentSearch.EditingField:Boolean;
var Focus:TWinControl;
begin
  Focus:=GetParentForm(Self).ActiveControl;
  Result:=Visible and ((Focus=FQuery) or (Focus=FValue));
end;
function TDocumentSearch.HandleKey(var Key:Word; Shift:TShiftState):Boolean;
begin
  Result:=False;
  if not Visible then Exit;
  if (Key=VK_ESCAPE) and (Shift=[]) then Run(faClose)
  else if (Key=VK_F3) and (Shift-[ssShift]=[]) then begin
    if ssShift in Shift then Run(faPrevious) else Run(faNext);
  end else if (Key=VK_RETURN) and EditingField then begin
    if ssShift in Shift then Run(faPrevious)
    else if GetParentForm(Self).ActiveControl=FValue then Run(faReplace)
    else if FTimer.Enabled then Run(faUpdate) else Run(faNext);
  end else Exit;
  Key:=0; Result:=True;
end;
end.
