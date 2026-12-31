{ SPDX-License-Identifier: GPL-3.0-or-later }
type
  TRibbonRow=class(TScrollBox)
  private
    Arrows:array[0..1] of TActionGlyphButton;
    Arranging:Boolean;
    procedure MoveBy(Delta:Integer);
    procedure Step(Sender:TObject);
    procedure Wheel(Sender:TObject; Shift:TShiftState; Delta:Integer; MousePos:TPoint; var Handled:Boolean);
    procedure Arrange(Sender:TObject);
    procedure VisibleChanged; override;
  public
    constructor Create(Page:TTabSheet; const Prefix:string); reintroduce;
    procedure Finish(LastGroup:TPanel);
  end;

constructor TRibbonRow.Create(Page:TTabSheet; const Prefix:string);
var I:Integer; B:TActionGlyphButton;
begin
  inherited Create(Page);
  Name:=Prefix+'RibbonContent'; HelpKeyword:='ribbon-content';
  BorderStyle:=bsNone; VertScrollBar.Visible:=False; HorzScrollBar.Visible:=False;
  Parent:=Page; Align:=alClient;
  for I:=0 to 1 do begin
    B:=TActionGlyphButton.Create(Page); Arrows[I]:=B;
    B.Name:=Prefix+'Scroll'+IntToStr(I); B.Width:=28; B.Tag:=I; B.Flat:=True;
    B.HelpKeyword:='ribbon-arrow'; B.Visible:=False; B.ShowHint:=True;
    if I=0 then begin B.Align:=alLeft; B.IconName:='sync-left'; B.Hint:='Previous commands'; end
    else begin B.Align:=alRight; B.IconName:='sync-right'; B.Hint:='More commands'; end;
    B.Parent:=Page; B.OnClick:=@Step;
  end;
end;
procedure TRibbonRow.Finish(LastGroup:TPanel);
begin
  LastGroup.OnChangeBounds:=@Arrange;
  OnResize:=@Arrange; OnMouseWheel:=@Wheel; Arrange(LastGroup);
end;
procedure TRibbonRow.Arrange(Sender:TObject);
var Overflow:Boolean;
begin
  if Arranging or (Parent=nil) or (csDestroying in Parent.ComponentState) or (csDestroying in ComponentState) then Exit;
  Arranging:=True;
  try
    if Sender is TPanel then HorzScrollBar.Range:=TPanel(Sender).BoundsRect.Right+8;
    {$IFDEF LCLgtk3}
    { GTK resets the scroll policy when it allocates a tab. Keep the
      viewport independent of the combined width of its groups. }
    if HandleAllocated then TGtk3ScrollingWinControl(Handle).HScrollBarPolicy:=GTK_POLICY_EXTERNAL;
    {$ENDIF}
    Overflow:=Visible and (Parent.Width<HorzScrollBar.Range);
    Arrows[0].Visible:=Overflow; Arrows[1].Visible:=Overflow;
    if HandleAllocated then
      HorzScrollBar.Position:=EnsureRange(HorzScrollBar.Position,0,Max(0,HorzScrollBar.Range-ClientWidth));
    Arrows[0].Enabled:=HorzScrollBar.Position>0;
    Arrows[1].Enabled:=HorzScrollBar.Position+ClientWidth<HorzScrollBar.Range;
  finally Arranging:=False; end;
end;
procedure TRibbonRow.VisibleChanged;
begin
  inherited;
  if Assigned(OnResize) then Arrange(nil);
end;
procedure TRibbonRow.MoveBy(Delta:Integer);
{$IFDEF LCLgtk3}var I:Integer;{$ENDIF}
begin
  HorzScrollBar.Position:=EnsureRange(HorzScrollBar.Position+Delta,0,Max(0,HorzScrollBar.Range-ClientWidth));
  Arrange(nil);
  {$IFDEF LCLgtk3}
  for I:=0 to ControlCount-1 do if Controls[I] is TPanel then Controls[I].Invalidate;
  {$ENDIF}
end;
procedure TRibbonRow.Step(Sender:TObject);
begin MoveBy(IfThen(TControl(Sender).Tag=0,-1,1)*Max(100,ClientWidth div 2)); end;
procedure TRibbonRow.Wheel(Sender:TObject; Shift:TShiftState; Delta:Integer; MousePos:TPoint; var Handled:Boolean);
begin
  Handled:=Arrows[0].Visible;
  if Handled then MoveBy(-Delta);
end;

procedure TMainForm.BuildRibbon;
const GroupHeight={$IFDEF LCLgtk3}90{$ELSE}80{$ENDIF};
var I,J,X,Slot:Integer; Row:TRibbonRow; G:TPanel; L:TLabel;
    B:TSpeedButton; C:TComboBox; MenuRoot,GroupMenu,FontItem,CrossReferences:TMenuItem; Ini:TIniFile; Separator:TBevel;
  procedure Tab(P:TTabSheet);
  var K:Integer;
  begin
    if P=HomeTab then MenuRoot:=FormatMenu
    else if P=InsertTab then MenuRoot:=InsertMenu
    else if P=EquationTab then MenuRoot:=NavigateMenu
    else if (P=ViewTab) or (P=FViewRibbon) then MenuRoot:=ViewMenu
    else if P=TablesTab then begin MenuRoot:=TMenuItem.Create(Self); MenuRoot.Caption:='&Table'; AppMenu.Items.Add(MenuRoot); end
    else if P=TheoremsTab then begin MenuRoot:=TMenuItem.Create(Self); MenuRoot.Caption:='Theorems'; AppMenu.Items.Add(MenuRoot); end
    else if P=CommandsTab then MenuRoot:=EditMenu
    else if (P=FiguresTab) or (P=ColorBoxesTab) or (P=ListingsTab) then MenuRoot:=FormatMenu
    else begin
      MenuRoot:=nil;
      for K:=0 to AppMenu.Items.Count-1 do if AppMenu.Items[K].Caption='References' then MenuRoot:=AppMenu.Items[K];
      if MenuRoot=nil then MenuRoot:=InsertMenu;
    end;
    for K:=0 to P.ControlCount-1 do P.Controls[K].Visible:=False;
    if Row<>nil then Row.Finish(G);
    Row:=TRibbonRow.Create(P,'Commands'); X:=6;
  end;
  procedure Group(const Title:string; Width:Integer=90; Commands:TMenuItem=nil);
  begin
    G:=TViewportPanel.Create(Self); G.Parent:=Row; G.SetBounds(X,2,Width,GroupHeight);
    G.BevelOuter:=bvNone; Inc(X,Width+8); Slot:=0;
    Separator:=TBevel.Create(Self); Separator.Parent:=Row; Separator.Shape:=bsLeftLine;
    Separator.SetBounds(X-4,7,2,64);
    GroupMenu:=Commands;
    if GroupMenu=nil then begin
      GroupMenu:=TMenuItem.Create(Self); GroupMenu.Caption:=Title; GroupMenu.Visible:=False; MenuRoot.Add(GroupMenu);
    end;
    L:=TLabel.Create(Self); L.Parent:=G; L.Caption:=Title; L.Alignment:=taCenter;
    L.AutoSize:=False; L.SetBounds(0,GroupHeight-18,Width,16); L.Font.Size:=9;
  end;
  function Button(const Title,Symbol:string; Left,Width:Integer; Event:TNotifyEvent):TSpeedButton;
  begin
    Result:=TCommandRibbonButton.Create(Self); Result.Parent:=G;
    if Left>=0 then Result.SetBounds(Left,4,Width,34) else begin
      Result.SetBounds(4+(Slot mod 2)*42,2+(Slot div 2)*30,38,28); Inc(Slot);
    end;
    Result.Caption:=Symbol; Result.Hint:=Title; Result.ShowHint:=True; Result.Flat:=True;
    Result.OnClick:=Event;
    if Symbol<>'' then begin
      Result.HelpKeyword:='literal'; Result.Font.Size:=14;
      if UTF8Length(Symbol)>5 then Result.Font.Size:=10;
      if (Length(Symbol)>UTF8Length(Symbol)) and (Pos('…',Symbol)=0) then begin
        Result.Font.Name:=MathFallbackFont;
        {$IFDEF WINDOWS}Result.Font.Style:=[fsBold];{$ENDIF}
      end;
    end;
  end;
  procedure InsertButton(const Title,Symbol:string; Event:TNotifyEvent; ID:Integer=0);
  begin Button(Title,Symbol,-1,38,Event).Tag:=ID; end;
  function DefinitionButton(const Title,Symbol:string; Left,Width,ID:Integer):TSpeedButton;
  var A:TMenuItem;
  begin
    Result:=Button(Title,Symbol,Left,Width,@DefinitionAction); Result.Tag:=ID;
    A:=TMenuItem.Create(Self); A.Caption:=Title; A.Tag:=ID; A.OnClick:=@DefinitionAction;
    GroupMenu.Add(A); GroupMenu.Visible:=True;
  end;
  function Command(Menu:TMenuItem; const Title,Code:string):TMenuItem;
  var K:Integer;
  begin
    for K:=0 to Menu.Count-1 do if Menu.Items[K].Hint=Code then Exit(Menu.Items[K]);
    Result:=TMenuItem.Create(Self); Result.Caption:=Title; Result.Hint:=Code;
    Result.OnClick:=@ToolCommandClick; Menu.Add(Result); Menu.Visible:=True;
  end;
  procedure Action(const Title,Code,Symbol:string; Left:Integer=-1; Width:Integer=34);
  var A:TMenuItem; Btn:TSpeedButton;
  begin
    A:=Command(GroupMenu,Title,Code);
    if Code='@bibliography' then FBibliographyCommand:=A;
    Btn:=Button(Title,Symbol,Left,Width,@RibbonAction); Btn.Tag:=PtrInt(A);
    TCommandRibbonButton(Btn).MenuCommand:=A;
  end;
  procedure SearchItem(const Title,Code:string; AAction:TFindAction; Key:TShortCut; Left:Integer=-1);
  var Item:TMenuItem; Btn:TSpeedButton;
  begin
    Item:=Command(GroupMenu,Title,Code);
    if Code='@DocumentGoTo' then Item.OnClick:=@GoToClick else Item.OnClick:=@FindClick;
    Item.ShortCut:=Key; Item.Tag:=Ord(AAction);
    if Left<0 then Exit;
    Btn:=Button(Title+' ('+ShortCutToText(Key)+')','',Left,36,@RibbonAction);
    Btn.Tag:=PtrInt(Item); TCommandRibbonButton(Btn).MenuCommand:=Item;
    Btn.Name:=Copy(Code,2,MaxInt)+'Button'; Btn.SetBounds(Left,33,36,26);
  end;
  function Environments(const Prefix,Extra:string):string;
  begin Result:=Prefix+StringReplace(EquationLayouts+' '+Extra,' ','|'+Prefix,[rfReplaceAll]); end;
  procedure Palette(const Title,Symbol,Commands:string; Left:Integer=-1; Width:Integer=38);
  var Btn:TSpeedButton; Pop:TPopupMenu; Code,LabelText:string;
  begin
    Pop:=TPopupMenu.Create(Self);
    if Commands='@textcolor:default' then Pop.OnPopup:=@TextColorMenu;
    for Code in Commands.Split(['|']) do begin
      LabelText:=Code;
      if (Copy(Code,1,5)='@new:') or (Copy(Code,1,5)='@env:') then LabelText:=Copy(Code,6,MaxInt)
      else if Copy(Code,1,12)='@bodyinsert:' then LabelText:=Copy(Code,13,MaxInt)
      else if Code='\ ' then LabelText:='Word space'
      else if (Commands=MathAccents) or (Title='Math fonts') then LabelText:=Copy(Code,2,MaxInt)
      else if Code='\dfrac' then LabelText:='Display fraction'
      else if Code='\tfrac' then LabelText:='Inline fraction'
      else if Code='\binom' then LabelText:='Binomial coefficient'
      else if Code='\dbinom' then LabelText:='Display binomial'
      else if Code='\tbinom' then LabelText:='Inline binomial'
      else if Code='\cfrac' then LabelText:='Continued fraction'
      else if Code='\genfrac' then LabelText:='Custom fraction'
      else if Code='@list:description' then LabelText:='Description list'
      else if Code='@textcolor:default' then LabelText:='Document default color';
      Command(Pop.Items,LabelText,Code); Command(GroupMenu,LabelText,Code);
    end;
    Btn:=Button(Title,Symbol,Left,Width,@RibbonDropDown); Btn.PopupMenu:=Pop;
    if Symbol<>'' then Btn.HelpKeyword:='dropdown';
  end;
  function Choice(const Choices,Hint:string; Left,Width,ID:Integer):TComboBox;
  var Menu,A:TMenuItem; K:Integer;
  begin
    Result:=TRibbonChoice.Create(Self); Result.Style:=csDropDownList; Result.Parent:=G;
    if ID<=3 then Result.SetBounds(Left,1,Width,28) else Result.SetBounds(Left,7,Width,30);
    {$IFDEF LCLgtk3}
    { A fixed row height avoids repeated GTK size requests when a selection changes. }
    Result.AutoSize:=False; Result.Height:=34;
    {$ENDIF}
    Result.Items.Delimiter:=';'; Result.Items.StrictDelimiter:=True;
    Result.Items.DelimitedText:=Choices; Result.ItemIndex:=0; Result.Hint:=Hint; Result.ShowHint:=True;
    Result.Tag:=ID; Result.OnChange:=@RibbonChoice;
    if ID in [1..3] then Result.OnEnter:=@StyleChoiceEntered;
    Menu:=TMenuItem.Create(Self); Menu.Caption:=Hint; Menu.Tag:=PtrInt(Result); GroupMenu.Add(Menu); GroupMenu.Visible:=True;
    if ID=3 then FParagraphMenu:=Menu;
    for K:=0 to Result.Items.Count-1 do begin
      A:=TMenuItem.Create(Self); A.Caption:=Result.Items[K]; A.Tag:=K; A.OnClick:=@RibbonChoiceMenu; Menu.Add(A);
    end;
  end;
  procedure MoveButton(Control:TSpeedButton; Left:Integer; const Title:string);
  begin
    Control.Parent:=G; Control.Visible:=True; Control.SetBounds(Left,4,34,34);
    Control.Hint:=Title; Control.Caption:=''; Control.Flat:=True;
  end;
  procedure RowAction(const Title,Code,Symbol:string; Left,Top:Integer);
  var Btn:TSpeedButton;
  begin
    Action(Title,Code,Symbol,Left,30); Btn:=TSpeedButton(G.Controls[G.ControlCount-1]);
    if Top=1 then Top:=2 else if Top=25 then Top:=32;
    Btn.Top:=Top; Btn.Height:=28; Btn.Font.Size:=10;
  end;
  procedure FontRow(Control:TControl);
  begin
    {$IFDEF LCLgtk3}Control.Top:=40;{$ELSE}Control.Top:=31;{$ENDIF}
    Control.Height:=28;
  end;
  procedure FontToggle(ID:Integer; const Title,Name,Symbol:string);
  var Item:TMenuItem;
  begin
    Action(Title,TextStylePrefix+Name,Symbol,60+30*(ID-30),29);
    B:=TSpeedButton(G.Controls[G.ControlCount-1]);
    B.AllowAllUp:=True; B.GroupIndex:=ID; FontRow(B);
    Item:=TCommandRibbonButton(B).MenuCommand; Item.OnClick:=@FormatClick;
    if Name='\underline' then Item.ShortCut:=ShortCut(VK_U,[ssCtrl]);
  end;
  procedure Alignment(const Title,Environment:string; Left:Integer);
  var Btn:TControl;
  begin
    Action(Title,'@bodyenv:'+Environment,'',Left,38);
    Btn:=G.Controls[G.ControlCount-1]; Btn.HelpKeyword:='align:'+Environment; FontRow(Btn);
  end;
begin
  FUpdatingRibbon:=True;
  try
  Ribbon.Height:=GroupHeight+{$IFDEF LCLgtk3}42{$ELSE}32{$ENDIF};
  Row:=nil; Tab(HomeTab);
  Group('Clipboard',112);
  MoveButton(HomeEditingPasteButton,0,'Paste'); HomeEditingPasteButton.SetBounds(0,2,42,56);
  MoveButton(HomeEditingCutButton,46,'Cut'); HomeEditingCutButton.SetBounds(46,2,30,28);
  MoveButton(HomeEditingCopyButton,78,'Copy'); HomeEditingCopyButton.SetBounds(78,2,30,28);
  MoveButton(HomeEditingSelectallButton,46,'Select all'); HomeEditingSelectallButton.SetBounds(46,32,64,28);
  Group('Font',336);
  C:=Choice('Roman;Sans serif;Monospace','Text font family',0,184,1); C.Name:='TextFamilyChoice';
  FFamilyChoice:=C;
  C:=Choice('tiny;scriptsize;footnotesize;small;normal;large;Large;LARGE;huge;Huge;Custom…','Text size',188,108,2);
  C.Name:='TextSizeChoice'; C.ItemIndex:=4;
  FSizeChoice:=C;
  MoveButton(HomeTextBoldButton,0,'Bold'); HomeTextBoldButton.Width:=29; FontRow(HomeTextBoldButton);
  MoveButton(HomeTextItalicButton,30,'Italic'); HomeTextItalicButton.Width:=29; FontRow(HomeTextItalicButton);
  BoldMenuItem.ShortCut:=ShortCut(VK_B,[ssCtrl]); ItalicMenuItem.ShortCut:=ShortCut(VK_I,[ssCtrl]);
  FontToggle(30,'Underline','\underline','U'); B.Font.Style:=[fsUnderline];
  FontToggle(31,'Sans serif (\textsf)','\textsf','S'); B.Font.Name:='Sans';
  FontToggle(32,'Monospace (\texttt)','\texttt','T'); B.Font.Name:=DefaultSourceFont;
  FontToggle(33,'Small caps (\textsc)','\textsc','Sc');
  FontToggle(34,'Slanted (\textsl)','\textsl','Sl'); B.Font.Style:=[fsItalic];
  FontToggle(35,'Upright (\textup)','\textup','Up'); B.Font.Size:=11;
  Action('Text color…','@textcolor','A',242,30); FontRow(G.Controls[G.ControlCount-1]);
  Palette('Text color options','','@textcolor:default',272,18);
  B:=TSpeedButton(G.Controls[G.ControlCount-1]); B.Font.Size:=9; FontRow(B);
  Action('Clear formatting','@clearformat','A×',296,32); G.Controls[G.ControlCount-1].Name:='ClearFormattingButton'; FontRow(G.Controls[G.ControlCount-1]);
  Group('Paragraph',176);
  C:=Choice('Normal','Heading style',0,176,3);
  C.Name:='ParagraphStyles'; C.OnDropDown:=@RefreshParagraphStyles;
  FParagraphChoice:=C;
  Alignment('Align left','flushleft',0);
  Alignment('Center','center',42);
  Alignment('Align right','flushright',84);
  Alignment('Justify (normal paragraph)','',126);
  Group('Editing',126);
  Action('Comment / uncomment','@comment','%',0,34);
  Button('Edit selection source in place (Ctrl+L)','</>',40,34,@SelectionSourceClick);
  Action('Properties…','@properties','',80,38);
  G.Controls[G.ControlCount-1].Name:='BodyCommandArgumentsButton';
  for I:=1 to G.ControlCount-1 do if G.Controls[I] is TSpeedButton then G.Controls[I].Height:=27;
  SearchItem('Find…','@DocumentFind',faFind,ShortCut(VK_F,[ssCtrl]),4);
  SearchItem('Replace…','@DocumentReplace',faShowReplace,ShortCut(VK_H,[ssCtrl]),44);
  SearchItem('Go to…','@DocumentGoTo',faFind,ShortCut(VK_G,[ssCtrl]),84);
  SearchItem('Find next','@DocumentNext',faNext,ShortCut(VK_F3,[]));
  SearchItem('Find previous','@DocumentPrevious',faPrevious,ShortCut(VK_F3,[ssShift]));
  FontItem:=TMenuItem.Create(Self); FontItem.Caption:='Edit command and arguments…'; FontItem.Hint:='@command';
  FontItem.OnClick:=@ToolCommandClick; GroupMenu.Add(FontItem);
  B:=nil; MenuRoot:=ViewMenu;
  GroupMenu:=TMenuItem.Create(Self); GroupMenu.Caption:='Full document source…'; GroupMenu.OnClick:=@FullSourceClick;
  GroupMenu.ShortCut:=ShortCut(VK_U,[ssCtrl,ssShift]); ViewMenu.Add(GroupMenu);
  Tab(InsertTab);
  Group('Lists');
  Action('Bulleted list','@list:itemize','• ≡');
  Action('Numbered list','@list:enumerate','1 ≡');
  Action('Description list','@list:description','a:');
  Group('Cross reference',100); CrossReferences:=GroupMenu;
  Action('Label…','@label',''); Action('Tag…','@tag','#');
  Action('Cite a label…','@citation','↗'); Action('Edit reference…','@editref','');
  Group('Environment');
  Action('Insert theorem…','@theorem','T+');
  Action('Insert environment…','@environmentinsert','');
  Action('Start appendices','@appendix','A+');
  Group('Commands');
  InsertButton('Define command','≔',@DefineCommandClick);
  InsertButton('Renew command','↻≔',@RenewCommandClick);
  InsertButton('Declare math operator','op',@DeclareOperatorClick);
  Group('Notes');
  InsertButton('Insert footnote','',@FootnoteClick);
  InsertButton('Insert footnote mark','',@FootnoteClick,1);
  InsertButton('Insert margin note','',@FootnoteClick,3);
  Group('Equation');
  Action('Insert inline formula','@new:inline','x');
  Action('Insert displayed formula','@new:display','[x]');
  Palette('Equation environment list','',Environments('@new:','gathered'));
  Group('Tables');
  Action('Insert table…','@tableinsert','');
  InsertButton('Import spreadsheet data','',@ImportDataClick);
  Group('Illustrations');
  Action('Insert image…','@figureinsert','');
  Action('Insert TikZ / PGFPlots…','@diagraminsert','');
  Action('Insert figure environment','@bodyinsert:figure','');
  Action('Include PDF pages…','@pdfinsert','');
  TablesTab:=TTabSheet.Create(Self); TablesTab.PageControl:=Ribbon; TablesTab.Caption:='Table';
  Tab(TablesTab);
  Group('Rows and columns',254);
  L:=TLabel.Create(Self); L.Parent:=G; L.SetBounds(2,4,54,18); L.Caption:='Rows'; L.Font.Size:=9;
  L:=TLabel.Create(Self); L.Parent:=G; L.SetBounds(2,36,54,18); L.Caption:='Columns'; L.Font.Size:=9;
  RowAction('Insert row above','@table:0','↑+',58,1); RowAction('Insert row below','@table:1','↓+',90,1);
  RowAction('Delete row','@table:2','R−',122,1); RowAction('Swap row up','@table:6','↑',154,1);
  RowAction('Swap row down','@table:7','↓',186,1); RowAction('Duplicate row','@table:8','',218,1);
  RowAction('Insert column before','@table:3','←+',58,25); RowAction('Insert column after','@table:4','→+',90,25);
  RowAction('Delete column','@table:5','C−',122,25); RowAction('Swap column left','@table:10','←',154,25);
  RowAction('Swap column right','@table:11','→',186,25); RowAction('Duplicate column','@table:9','',218,25);
  Group('Cells',88); Action('Merge selected cells','@table:12','',0,38); Action('Split cell','@table:13','',42,38);
  Group('Lines',186); Action('Table lines…','@tablelines','',0,42);
  RowAction('Add top border','@border:0','┬+',46,1); RowAction('Add bottom border','@border:1','┴+',80,1);
  RowAction('Add left border','@border:2','├+',114,1); RowAction('Add right border','@border:3','┤+',148,1);
  RowAction('Delete top border','@border:4','┬−',46,25); RowAction('Delete bottom border','@border:5','┴−',80,25);
  RowAction('Delete left border','@border:6','├−',114,25); RowAction('Delete right border','@border:7','┤−',148,25);
  Group('Caption',52); Action('Caption and float placement…','@floatcaption','',0,44);
  Group('Properties',52); Action('Table environment options…','@environmentoptions','',0,44);
  FiguresTab:=TTabSheet.Create(Self); FiguresTab.Name:='FiguresTab'; FiguresTab.PageControl:=Ribbon; FiguresTab.Caption:='Figure';
  Tab(FiguresTab);
  Group('Image',88);
  Action('Insert image…','@figureinsert','',0,38);
  Action('Edit figure image…','@figureedit','',44,38); FigureImageButton:=TSpeedButton(G.Controls[G.ControlCount-1]);
  Group('Drawing',52);
  Action('Edit TikZ / PGFPlots…','@diagramedit','',0,44); FigureDiagramButton:=TSpeedButton(G.Controls[G.ControlCount-1]);
  Group('Caption',52);
  Action('Caption and float placement…','@floatcaption','',0,44); FigureCaptionButton:=TSpeedButton(G.Controls[G.ControlCount-1]);
  Tab(EquationTab);
  Group('Symbols');
  Action('Symbol gallery…','@symbols','α β');
  Action('Arrows…','@arrows','⇄');
  Action('Functions and limits…','@functions','sin');
  Action('Insert math command…','@mathcommand','f+');
  Group('Structure',244);
  RowAction('Superscript','^{}','',0,2); RowAction('Subscript','_{}','',36,2);
  RowAction('Square root','\sqrt','',72,2); RowAction('Nth root','@nroot','',108,2);
  RowAction('Fraction','\frac','',0,32); RowAction('Matrix…','@matrix','',36,32);
  Action('Paired delimiters…','@delimiters','( )',72,66); FontRow(G.Controls[G.ControlCount-1]);
  Palette('Large operators','∑','\sum|\prod|\coprod|\int|\iint|\iiint|\oint|\bigcup|\bigcap|\lim',144,44);
  Palette('Math spaces','␣','\,|\:|\;|\!|\ |\quad|\qquad',192,44);
  Palette('Accents','â',MathAccents,144,44); FontRow(G.Controls[G.ControlCount-1]);
  Palette('Fraction styles','','\'+StringReplace(AMSFractions,' ','|\',[rfReplaceAll]),192,44);
  FontRow(G.Controls[G.ControlCount-1]);
  Group('Math fonts',98); Palette('Math fonts','ℝ','\mathrm|\mathit|\mathbf|\mathsf|\mathtt|\mathcal|\mathscr|\mathbb|\mathfrak',0,94);
  Group('Environments',112); Palette('Math environments','aligned',
    Environments('@env:','aligned gathered cases'),0,108);
  Group('Rows and columns',148);
  for I:=0 to 7 do begin
    if I<6 then J:=I mod 3 else J:=3;
    RowAction(GridLabels[I],'@grid:'+IntToStr(I),'',J*36,IfThen(I in [0,1,2,6],2,32));
  end;
  Group('Display style',100); Action('Inline','@inline','x',0,44); Action('Displayed','@display','[x]',48,46);
  Group('Edit',48); Action('Edit this equation source','@formulasource','</>',4,38);
  FormulaSourceButton:=TSpeedButton(G.Controls[G.ControlCount-1]);
  FormulaSourceButton.Name:='FormulaSourceButton'; FormulaSourceButton.AllowAllUp:=True; FormulaSourceButton.GroupIndex:=36;
  for I:=0 to Ribbon.PageCount-1 do if Ribbon.Pages[I].Caption='References' then begin Tab(Ribbon.Pages[I]); Break; end;
  Group('Contents',126);
  Action('Table of contents','@bodyinsert:\tableofcontents','',0);
  Action('List of figures','@bodyinsert:\listoffigures','',42);
  Action('List of tables','@bodyinsert:\listoftables','',84);
  Group('Labels',84,CrossReferences); Action('Label…','@label','',0); Action('Tag…','@tag','#',42);
  Group('Cite',198,CrossReferences); Action('Choose reference and type…','@citation','Cite…',0,110); Action('Edit reference…','@editref','',122,66);
  Group('Bibliography',204); Action('Bibliography configuration…','@bibliography','',0);
  Action('Insert bibliography list…','@bibliographyinsert','≡+',40,38);
  Action('Bibliography citation…','@bibcite','Cite key…',84,112);
  TheoremsTab:=TTabSheet.Create(Self); TheoremsTab.PageControl:=Ribbon; TheoremsTab.Caption:='Theorems';
  Tab(TheoremsTab);
  Group('Theorems',152);
  Action('Insert theorem…','@theorem','T+',0,42);
  Action('Manage theorem environments…','@theoremmanager','',46,48);
  Action('Edit theorem title','@theoremtitle','',98,42);
  CommandsTab:=TTabSheet.Create(Self); CommandsTab.Name:='CommandDefinitionTab'; CommandsTab.PageControl:=Ribbon; CommandsTab.Caption:='Command definition'; Tab(CommandsTab);
  Group('Arguments',92);
  DefinitionButton('Add required argument','{#}',4,38,0);
  DefinitionButton('Add optional argument','[#]',48,38,1);
  Group('Definition',306);
  DefinitionKind:=TRibbonChoice.Create(Self); DefinitionKind.Style:=csDropDownList; DefinitionKind.Parent:=G; DefinitionKind.Name:='DefinitionKind';
  DefinitionKind.SetBounds(4,7,210,28);
  DefinitionKind.Items.CommaText:='Define,Renew,Provide,Declare,Robust,"Math operator","Operator with limits","TeX definition"';
  DefinitionKind.Hint:='Definition form: newcommand, renewcommand, providecommand, DeclareDocumentCommand or DeclareRobustCommand'; DefinitionKind.ShowHint:=True;
  DefinitionKind.OnChange:=@DefinitionKindChanged;
  DefinitionButton('Configure definition arguments…','',220,38,3);
  DefinitionSourceButton:=DefinitionButton('Edit definition source','</>',264,38,4);
  DefinitionSourceButton.GroupIndex:=12; DefinitionSourceButton.AllowAllUp:=True;
  ColorBoxesTab:=TTabSheet.Create(Self); ColorBoxesTab.Name:='ColorBoxesTab';
  ColorBoxesTab.PageControl:=Ribbon; ColorBoxesTab.Caption:='Box'; Tab(ColorBoxesTab);
  Group('Box',88);
  Action('Box settings…','@boxoptions','',0,38);
  Action('Edit box source','@boxsource','',44,38);
  ListingsTab:=TTabSheet.Create(Self); ListingsTab.Name:='ListingsTab';
  ListingsTab.PageControl:=Ribbon; ListingsTab.Caption:='Listing'; Tab(ListingsTab);
  Group('Code listing',44);
  Action('Listing options…','@environmentoptions:lstlisting','',0);
  FViewRibbon:=TTabSheet.Create(Self); FViewRibbon.Name:='DocumentViewTab';
  FViewRibbon.PageControl:=Ribbon; FViewRibbon.Caption:='View'; Tab(FViewRibbon);
  Group('Document views',264);
  MoveButton(HomeModeEquationButton,0,'Visual editor');
  MoveButton(HomeModeSourceButton,42,'Source editor');
  MoveButton(HomeModePreviewButton,84,'Open compiled PDF (Ctrl+R)');
  Button('Full document source','',126,36,@FullSourceClick);
  B:=Button('Paged TeX editor','',168,36,@PagedViewClick); B.Name:='PagedEditorButton';
  B:=Button('Source / compiled PDF','',210,36,@SplitViewClick); B.Name:='SourcePDFButton';
  Group('Locate',88);
  Button('Go to preview position in full source','',0,36,@LocateSourceFromPreview);
  Button('Show source position in preview','',42,36,@LocatePreviewFromSource);
  Group('Preview',88);
  Button('Refresh preview','',0,36,@PreviewClick);
  Button('Export PDF…','',42,36,@ExportPDF);
  Group('Show',192);
  FNavigationCheck:=TCheckBox.Create(Self); FNavigationCheck.Name:='NavigationCheck'; FNavigationCheck.Parent:=G;
  FNavigationCheck.SetBounds(4,0,140,26); FNavigationCheck.Caption:='Navigation panel'; FNavigationCheck.OnClick:=@ToggleNavigation;
  FInlineSubfilesCheck:=TCheckBox.Create(Self); FInlineSubfilesCheck.Parent:=G; FInlineSubfilesCheck.Name:='InlineSubfilesCheck';
  FInlineSubfilesCheck.SetBounds(4,27,140,26); FInlineSubfilesCheck.Caption:='Subfiles in place'; FInlineSubfilesCheck.OnClick:=@ToggleInlineSubfiles;
  B:=Button('Focus / fullscreen (F11)','',148,36,@FocusModeClick); B.Name:='FocusModeButton'; B.GroupIndex:=99; B.AllowAllUp:=True;
  Group('Zoom',112);
  ZoomChoice:=Choice('Fit Width;100%;50%;75%;125%;150%;200%','Preview scale',0,108,5);
  SelectZoom(ZoomChoice,FPreviewPercent);
  Tab(ViewTab); ViewTab.Caption:='Settings';
  Group('Document',170);
  Button('Preamble and document settings','',0,36,@PreambleClick);
  Button('Compiler log','',40,36,@LogClick);
  B:=Button('Document information','',80,36,@DocumentInfoClick); B.Name:='DocumentInformation';
  Engine.Parent:=G; Engine.Visible:=True; Engine.SetBounds(0,34,160,28);
  Group('Editor options',132);
  B:=Button('Source editor settings','',0,36,@PreferencesClick); B.Name:='SourceSettingsButton';
  Button('Keyboard shortcuts','',44,36,@ShortcutsClick);
  Button('Appearance and settings','',88,36,@PreferencesClick);
  Group('Appearance',170);
  AppearanceChoice:=Choice('Light;Dark;Follow system','Appearance (applies immediately)',0,166,4);
  AppearanceChoice.ItemIndex:=Ord(AppearanceMode);
  Group('System',132);
  Button('Add-ons and external tools','',0,36,@AddonsClick);
  Button('Check environment and dependencies','',44,36,@EnvironmentCheckClick);
  Button('About PasTeX','',88,36,@AboutClick);
  Row.Finish(G);
  HomeTab.PageIndex:=0; InsertTab.PageIndex:=1;
  for I:=0 to Ribbon.PageCount-1 do if Ribbon.Pages[I].Caption='References' then begin Ribbon.Pages[I].PageIndex:=2; Break; end;
  TablesTab.PageIndex:=3; FiguresTab.PageIndex:=4; EquationTab.PageIndex:=5; TheoremsTab.PageIndex:=6;
  CommandsTab.PageIndex:=7; ColorBoxesTab.PageIndex:=8; ListingsTab.PageIndex:=9; FViewRibbon.PageIndex:=10; ViewTab.PageIndex:=11;
  RetainTabPages(Ribbon);
  SetPageVisible(TablesTab,False); SetPageVisible(FiguresTab,False); SetPageVisible(EquationTab,False);
  SetPageVisible(TheoremsTab,False); SetPageVisible(CommandsTab,False);
  SetPageVisible(ColorBoxesTab,False); SetPageVisible(ListingsTab,False);
  FormatMenu.Caption:='F&ormat';
  for I:=InsertMenu.Count-1 downto 0 do if InsertMenu.Items[I].Hint='@theoremtitle' then InsertMenu.Items[I].Free;
  BuildMenu;
  { Replace old quick bar controls, retaining the three existing actions. }
  for I:=0 to QuickAccessBar.ControlCount-1 do QuickAccessBar.Controls[I].Visible:=False;
  QuickUndoButton.Caption:=''; QuickRedoButton.Caption:=''; QuickSaveButton.Caption:='';
  QuickUndoButton.Hint:='Undo'; QuickRedoButton.Hint:='Redo'; QuickSaveButton.Hint:='Save';
  QuickUndoList:=TSpeedButton.Create(Self); QuickUndoList.Parent:=QuickAccessBar;
  QuickUndoList.Name:='QuickUndoHistory'; QuickUndoList.Hint:='Undo history'; QuickUndoList.OnClick:=@HistoryClick; QuickUndoList.Tag:=0;
  QuickRedoList:=TSpeedButton.Create(Self); QuickRedoList.Parent:=QuickAccessBar;
  QuickRedoList.Name:='QuickRedoHistory'; QuickRedoList.Hint:='Redo history'; QuickRedoList.OnClick:=@HistoryClick; QuickRedoList.Tag:=1;
  for J:=0 to 3 do begin
    B:=TSpeedButton.Create(Self); B.Parent:=QuickAccessBar; B.Name:='QuickExtra'+IntToStr(J);
    case J of
      0:begin B.Hint:='New'; B.OnClick:=@NewClick; end;
      1:begin B.Hint:='Open'; B.OnClick:=@OpenClick; end;
      2:begin B.Hint:='Refresh preview'; B.OnClick:=@PreviewClick; end;
      3:begin B.Hint:='Settings'; B.OnClick:=@PreferencesClick; end;
    end;
  end;
  B:=TSpeedButton.Create(Self); B.Parent:=QuickAccessBar; B.Name:='QuickCustomize';
  B.Hint:='Customize quick access toolbar';
  B.OnClick:=@ConfigureQuickAccess;
  FCommandSearchButton:=TSpeedButton.Create(Self); FCommandSearchButton.Parent:=QuickAccessBar;
  FCommandSearchButton.Name:='FindCommandButton'; FCommandSearchButton.Caption:='Find a command…';
  FCommandSearchButton.Spacing:=7; FCommandSearchButton.Hint:='Find a command (Alt+Q)';
  FCommandSearchButton.ShowHint:=True; FCommandSearchButton.OnClick:=@FindCommandClick; FCommandSearchButton.Flat:=True;
  Ini:=TIniFile.Create(GetAppConfigFile(False));
  try
    QuickUndoButton.Visible:=Ini.ReadBool('QuickAccess','Undo',True);
    QuickRedoButton.Visible:=Ini.ReadBool('QuickAccess','Redo',True);
    QuickSaveButton.Visible:=Ini.ReadBool('QuickAccess','Save',True);
    for J:=0 to 3 do TControl(FindComponent('QuickExtra'+IntToStr(J))).Visible:=Ini.ReadBool('QuickAccess','Extra'+IntToStr(J),J=1);
    FQuickOrder:=TStringList.Create;
    if Ini.ValueExists('QuickAccess','Order') then FQuickOrder.CommaText:=Ini.ReadString('QuickAccess','Order','')
    else for J:=0 to 6 do if QuickActionControl(J).Visible then FQuickOrder.Add(IntToStr(J));
    for J:=0 to FQuickOrder.Count-1 do
    begin
      FQuickOrder[J]:=StringReplace(FQuickOrder[J],'ribbon:Color box/','ribbon:Box/',[]);
      FQuickOrder[J]:=StringReplace(FQuickOrder[J],'ribbon:Home/Edit command and arguments…','ribbon:Home/Properties…',[]);
    end;
    FRibbonFullHeight:=Ribbon.Height; FRibbonCollapsed:=Ini.ReadBool('View','CollapsedRibbon',False);
    SetMenuChecked(TMenuItem(FindComponent('CollapseRibbonMenu')),FRibbonCollapsed);
  finally Ini.Free; end;
  BuildQuickCatalog; UpdateRibbonVisibility; LayoutQuickAccess;
  QuickAccessBar.OnResize:=@LayoutQuickAccess;
  StatusZoomLabel.Cursor:=crHandPoint; StatusZoomLabel.Hint:='Preview scale and fitting options'; StatusZoomLabel.ShowHint:=True; StatusZoomLabel.OnClick:=@StatusZoomClick;
  { Source tools stay next to the source editor, including an automatic-height reset. }
  B:=TSpeedButton.Create(Self); B.Parent:=SourceTools; B.SetBounds(42,2,108,28);
  B.Name:='SourceFitContent'; B.Caption:='Fit content'; B.HelpKeyword:='literal'; B.Hint:='Restore automatic source editor height';
  B.Tag:=-1; B.OnClick:=@RibbonAction;
  SelectTabPage(HomeTab);
  finally FUpdatingRibbon:=False; end;
end;

procedure TMainForm.UpdateContextTabs(InEquation,InTable,InTheorem:Boolean; ActivateTab,InFigure:Boolean);
var NewEquation,NewTable,NewFigure,NewTheorem,NewDefinition,InDefinition,ChangedTabs:Boolean;
    InColorBox,InListing,NewColorBox,NewListing:Boolean;
begin
  if TablesTab=nil then Exit;
  RetainTabPages(Ribbon);
  NewEquation:=InEquation and not EquationTab.TabVisible;
  NewTable:=InTable and not TablesTab.TabVisible;
  NewFigure:=InFigure and not FiguresTab.TabVisible;
  NewTheorem:=InTheorem and not TheoremsTab.TabVisible;
  InDefinition:=(BodyEditing or FPreambleEditing) and CurrentVisualEditor.EditingDefinition;
  NewDefinition:=InDefinition and not CommandsTab.TabVisible;
  InColorBox:=BodyEditing and not FPreambleEditing and (FormulaEditor.CurrentBoxSource<>'');
  InListing:=BodyEditing and not FPreambleEditing and (FormulaEditor.CurrentEnvironmentSource('lstlisting')<>'');
  NewColorBox:=InColorBox and not ColorBoxesTab.TabVisible; NewListing:=InListing and not ListingsTab.TabVisible;
  ChangedTabs:=(InEquation<>EquationTab.TabVisible) or (InTable<>TablesTab.TabVisible) or (InFigure<>FiguresTab.TabVisible) or
    (InTheorem<>TheoremsTab.TabVisible) or (InDefinition<>CommandsTab.TabVisible) or
    (InColorBox<>ColorBoxesTab.TabVisible) or (InListing<>ListingsTab.TabVisible);
  if ((Ribbon.ActivePage=EquationTab) and not InEquation) or
     ((Ribbon.ActivePage=TablesTab) and not InTable) or
     ((Ribbon.ActivePage=FiguresTab) and not InFigure) or
     ((Ribbon.ActivePage=TheoremsTab) and not InTheorem) or
     ((Ribbon.ActivePage=CommandsTab) and not InDefinition) or
     ((Ribbon.ActivePage=ColorBoxesTab) and not InColorBox) or
     ((Ribbon.ActivePage=ListingsTab) and not InListing) then SelectTabPage(HomeTab);
  SetPageVisible(EquationTab,InEquation); SetPageVisible(TablesTab,InTable); SetPageVisible(TheoremsTab,InTheorem);
  SetPageVisible(FiguresTab,InFigure);
  FigureImageButton.Enabled:=InFigure; FigureDiagramButton.Enabled:=InFigure; FigureCaptionButton.Enabled:=InFigure;
  if InFigure and BodyEditing then begin
    FigureImageButton.Enabled:=FormulaEditor.CurrentFigureSource<>'';
    FigureDiagramButton.Enabled:=FormulaEditor.CurrentDiagramSource<>'';
    FigureCaptionButton.Enabled:=FormulaEditor.CurrentFloatSource<>'';
  end;
  SetPageVisible(CommandsTab,InDefinition); if InDefinition then RefreshDefinitionControls;
  SetPageVisible(ColorBoxesTab,InColorBox); SetPageVisible(ListingsTab,InListing);
  UpdateCommandAvailability(InEquation,InTable,InFigure,InTheorem);
  if ChangedTabs then RefreshTabTheme(Ribbon);
  if ActivateTab then begin
    if NewDefinition then SelectTabPage(CommandsTab)
    else if NewEquation then SelectTabPage(EquationTab)
    else if NewTable then SelectTabPage(TablesTab)
    else if NewFigure then SelectTabPage(FiguresTab)
    else if NewTheorem then SelectTabPage(TheoremsTab)
    else if NewColorBox then SelectTabPage(ColorBoxesTab)
    else if NewListing then SelectTabPage(ListingsTab);
  end;
end;
procedure TMainForm.UpdateCommandAvailability(InEquation,InTable,InFigure,InTheorem:Boolean);
var Visual:TMathEditor; States:TTableActionStates; Command,Environment,Figure,Drawing,Float,BoxSource:string;
    I:Integer; C:TComponent; B:TCommandRibbonButton; M:TMenuItem; Editable,SourceMode,Plain,Rows,Columns:Boolean;
  function UsesAction(Event:TNotifyEvent):Boolean;
  begin Result:=TMethod(B.OnClick).Code=TMethod(Event).Code; end;
  function Available(const Code:string; Previous:Boolean):Boolean;
  var N:Integer; Name:string;
  begin
    Result:=Previous;
    if Copy(Code,1,7)='@table:' then begin
      N:=StrToIntDef(Copy(Code,8,MaxInt),-1); Result:=False;
      if (N>=0) and (N<=13) then Result:=InTable and (SourceMode or States[N]);
    end else if Copy(Code,1,8)='@border:' then begin
      N:=StrToIntDef(Copy(Code,9,MaxInt),-1); Result:=False;
      if (N>=0) and (N<=7) then Result:=InTable and (SourceMode or States[14+N]);
    end else if Copy(Code,1,6)='@grid:' then begin
      N:=StrToIntDef(Copy(Code,7,MaxInt),-1); Result:=((N in [0..2,6]) and Rows) or ((N in [3..5,7]) and Columns);
    end else if Code='@properties' then Result:=Editable and ((Command<>'') or (Environment<>'') or InTable or InFigure or InTheorem)
    else if Code='@command' then Result:=Editable and (Command<>'')
    else if Code='@editref' then Result:=Editable and (IsLabelReference(Command) or IsCitationCommand(Command) or
      (Command='label') or (Command='tag'))
    else if Code='@theoremtitle' then Result:=InTheorem
    else if Code='@figureedit' then Result:=InFigure and (Figure<>'') and (Pos('\includepdf',Figure)<>1)
    else if Code='@pdfedit' then Result:=InFigure and (Pos('\includepdf',Figure)=1)
    else if Code='@diagramedit' then Result:=InFigure and (Drawing<>'')
    else if Code='@floatcaption' then Result:=InFigure and (Float<>'')
    else if (Code='@boxoptions') or (Code='@boxsource') then Result:=BoxSource<>''
    else if Code='@tablelines' then Result:=InTable
    else if Code='@environmentoptions' then Result:=Environment<>''
    else if Copy(Code,1,20)='@environmentoptions:' then begin
      Name:=Copy(Code,21,MaxInt); N:=Pos(':',Name); if N>0 then Name:=Copy(Name,1,N-1);
      Result:=Visual.CurrentEnvironmentSource(Name)<>'';
    end
    else if Code='@bibliography' then Result:=not PluginSourceActive
    else if Code='@bibliographyinsert' then
      Result:=Editable and not (Document.PreambleOnly or FPreambleEditing or InEquation or InTable or InFigure)
    else if Code='@tag' then Result:=InEquation
    else if (Code='@tableinsert') or (Code='@figureinsert') or (Code='@diagraminsert') or (Code='@pdfinsert') or
      (Code='@appendix') or (Code='@environmentinsert') or (Copy(Code,1,12)='@bodyinsert:') or
      (Copy(Code,1,6)='@list:') or (Code='@theorem') then Result:=Editable and not InEquation;
  end;
begin
  Visual:=CurrentVisualEditor; if Visual=nil then Exit;
  SourceMode:=Editor.Visible; Editable:=not PluginSourceActive and (not Document.PreambleOnly or FPreambleEditing);
  Command:=Visual.CurrentCommandName; Environment:=Visual.CurrentEnvironmentName;
  if SourceMode then begin
    I:=LastDelimiter('\',FSourceCommandPath); Command:='';
    if I>0 then Command:=ReadTeXCommand(FSourceCommandPath,I);
  end;
  BoxSource:=Visual.CurrentBoxSource;
  { Moving within ordinary body text keeps the same set of commands. }
  Plain:=Editable and not SourceMode and not FPreambleEditing and not InEquation and not InTable
    and not InFigure and not InTheorem and (Command='') and (Environment='') and (BoxSource='');
  if Plain and FPlainCommandsCurrent then begin SyncQuickAccess; Exit; end;
  FPlainCommandsCurrent:=Plain;
  Rows:=InEquation and Visual.CanEditGrid(6); Columns:=Rows and Visual.CanEditGrid(7);
  Figure:=''; Drawing:=''; Float:=''; FillChar(States,SizeOf(States),0);
  if InTable and not SourceMode then Visual.GetTableActions(States);
  if InFigure then begin Figure:=Visual.CurrentFigureSource; Drawing:=Visual.CurrentDiagramSource; Float:=Visual.CurrentFloatSource; end;
  for I:=0 to ComponentCount-1 do begin
    C:=Components[I];
    if C is TMenuItem then begin
      M:=TMenuItem(C);
      if (M.Hint<>'') and (M.Hint[1]='@') then M.Enabled:=Available(M.Hint,M.Enabled);
    end;
  end;
  for I:=0 to ComponentCount-1 do if Components[I] is TCommandRibbonButton then begin
    B:=TCommandRibbonButton(Components[I]);
    if B.MenuCommand<>nil then B.Enabled:=B.MenuCommand.Enabled
    else if UsesAction(@FootnoteClick) or UsesAction(@ImportDataClick) then
      B.Enabled:=Editable and not InEquation and not FPreambleEditing
    else if UsesAction(@DefineCommandClick) or UsesAction(@RenewCommandClick) or UsesAction(@DeclareOperatorClick) then
      B.Enabled:=Editable
    else if UsesAction(@SelectionSourceClick) then B.Enabled:=Editable and not FPreambleEditing;
  end;
  SyncQuickAccess;
end;
procedure TMainForm.RefreshDefinitionControls;
var D:TCommandDefinition;
begin
  ReadCommandDefinition(CurrentVisualEditor.CurrentDefinitionSource,D);
  SetButtonDown(DefinitionSourceButton,CurrentVisualEditor.DefinitionSourceEditing);
  FUpdatingDefinition:=True;
  try
    DefinitionKind.ItemIndex:=-1;
    case D.Command of
      'newcommand','NewDocumentCommand','NewExpandableDocumentCommand':DefinitionKind.ItemIndex:=0;
      'renewcommand','RenewDocumentCommand','RenewExpandableDocumentCommand':DefinitionKind.ItemIndex:=1;
      'providecommand','ProvideDocumentCommand','ProvideExpandableDocumentCommand':DefinitionKind.ItemIndex:=2;
      'DeclareDocumentCommand','DeclareExpandableDocumentCommand':DefinitionKind.ItemIndex:=3;
      'DeclareRobustCommand':DefinitionKind.ItemIndex:=4;
      'DeclareMathOperator':DefinitionKind.ItemIndex:=5+Ord(D.Starred);
      'def','gdef','edef','xdef':DefinitionKind.ItemIndex:=7;
    end;
  finally FUpdatingDefinition:=False; end;
end;
procedure TMainForm.DefinitionKindChanged(Sender:TObject);
const Kinds:array[0..7] of string=('newcommand','renewcommand','providecommand','DeclareDocumentCommand',
  'DeclareRobustCommand','DeclareMathOperator','DeclareMathOperator*','def');
var Source,Replacement:string;
begin
  if FUpdatingDefinition or (DefinitionKind.ItemIndex<0) then Exit;
  if (DefinitionKind.ItemIndex in [5,6]) and not FPreambleEditing then begin
    StatusText:='Declare math operators in the preamble using Insert, Commands.'; RefreshDefinitionControls; Exit;
  end;
  Source:=CurrentVisualEditor.CurrentDefinitionSource;
  Replacement:=DefinitionChangeKind(Source,Kinds[DefinitionKind.ItemIndex]);
  if Replacement<>Source then CurrentVisualEditor.ReplaceDefinition(Replacement);
  if (Replacement=Source) and (DefinitionKind.ItemIndex in [5,6,7]) then
    StatusText:='This definition form cannot preserve the current arguments.';
  RefreshDefinitionControls;
end;
procedure TMainForm.DefinitionAction(Sender:TObject);
var D:TDefinitionForm;
begin
  if not CurrentVisualEditor.EditingDefinition then Exit;
  case TComponent(Sender).Tag of
    0:CurrentVisualEditor.EditDefinitionArguments(False);
    1:CurrentVisualEditor.EditDefinitionArguments(True);
    3:begin
      D:=TDefinitionForm.Create(Self);
      try D.BodyEditor.Font.Assign(Editor.Font); D.LoadSource(CurrentVisualEditor.CurrentDefinitionSource); if D.ShowModal=mrOK then CurrentVisualEditor.ReplaceDefinition(D.Source);
      finally D.Free; end;
    end;
    4:CurrentVisualEditor.ToggleDefinitionSource;
  end;
  RefreshDefinitionControls;
end;

procedure TMainForm.TextColorMenu(Sender:TObject);
const Standard:array[0..9] of string=('Black','Gray','Red','Orange','Brown','Green','Teal','Blue','Purple','White');
var Popup:TPopupMenu; Group,More:TMenuItem; Palette:TTeXPalette; Labels:TStringList; Key:string; I:Integer;
  procedure Swatch(ParentItem:TMenuItem; const Name,Title:string);
  var Item:TMenuItem; Side:Integer;
  begin
    Item:=TMenuItem.Create(Popup); Item.Caption:=StringReplace(Title,'&','&&',[rfReplaceAll]);
    Item.Hint:='@namedcolor:'+Name; Item.OnClick:=@ToolCommandClick;
    Side:=Scale96ToForm(16);
    Item.Bitmap.SetSize(Side,Side);
    Item.Bitmap.Canvas.Brush.Color:=Palette.Color(Name);
    Item.Bitmap.Canvas.Pen.Color:=clGray;
    Item.Bitmap.Canvas.Rectangle(0,0,Side,Side);
    Item.Bitmap.Transparent:=True;
    ParentItem.Add(Item);
  end;
begin
  Popup:=TPopupMenu(Sender);
  while Popup.Items.Count>1 do Popup.Items[1].Free;
  if BodyEditing then Palette:=DocumentPalette(FormulaEditor.ColorContext)
  else Palette:=DocumentPalette(Document.Preamble);
  Labels:=TStringList.Create;
  try
    Palette.ListNames(Labels,False);
    if Labels.Count>0 then begin
      Group:=TMenuItem.Create(Popup); Group.Caption:='Document colors'; Popup.Items.Add(Group);
      for I:=0 to Min(Labels.Count,MenuEntryLimit)-1 do Swatch(Group,Labels[I],Labels[I]);
      if Labels.Count>MenuEntryLimit then begin
        More:=TMenuItem.Create(Popup); More.Caption:=Format('Search all %d…',[Labels.Count]);
        More.Hint:='@namedcolor:'; More.OnClick:=@ToolCommandClick; Group.Add(More);
      end;
    end;
    Popup.Items.AddSeparator;
    for Key in Standard do Swatch(Popup.Items,LowerCase(Key),Key);
  finally Labels.Free; end;
end;

procedure TMainForm.RibbonDropDown(Sender:TObject);
var B:TSpeedButton; P:TPoint;
begin
  B:=TSpeedButton(Sender); P:=B.ClientToScreen(Point(0,B.Height));
  B.PopupMenu.PopUp(P.X,P.Y);
end;
procedure TMainForm.RibbonChoiceMenu(Sender:TObject);
var C:TComboBox;
begin
  C:=TComboBox(Pointer(TMenuItem(Sender).Parent.Tag)); C.ItemIndex:=TMenuItem(Sender).Tag;
  RibbonChoice(C);
end;
procedure TMainForm.RibbonAction(Sender:TObject);
begin
  if TComponent(Sender).Tag=-1 then begin FSourceHeight:=0; LayoutCards(nil); Exit; end;
  TMenuItem(Pointer(TComponent(Sender).Tag)).Click;
end;

procedure TMainForm.RefreshParagraphStyles(Sender:TObject);
var C:TComboBox; Names,Headings:TStringList; Entry,Title,Styles:string; WasUpdating:Boolean;
  procedure Add(const Title,Command:string);
  var Item:TMenuItem;
  begin
    Item:=TMenuItem.Create(Self); Item.Caption:=Title; Item.Hint:=Command; Item.Tag:=C.Items.Count;
    Item.OnClick:=@RibbonChoiceMenu; FParagraphMenu.Add(Item); C.Items.AddObject(Title,Item);
  end;
begin
  C:=FParagraphChoice;
  if (C=nil) or (FParagraphMenu=nil) or (FormulaEditor=nil) then Exit;
  Names:=TStringList.Create; Headings:=TStringList.Create; WasUpdating:=FUpdatingRibbon; FUpdatingRibbon:=True;
  try
    if not BodyEditing and (PreviewContext<>nil) then begin
      PreviewContext.TheoremNames(Names); PreviewContext.HeadingNames(Headings);
    end else begin
      FormulaEditor.TheoremNames(Names); FormulaEditor.HeadingNames(Headings);
    end;
    if (Pos('amsthm',Document.Preamble)>0) and (Names.IndexOf('proof')<0) then Names.Add('proof');
    Styles:=Headings.Text+#0+Names.Text;
    if Styles<>FParagraphStyles then begin
      C.Items.BeginUpdate;
      try
        C.Items.Clear; FParagraphMenu.Clear; Add('Normal','@heading:');
        for Entry in Headings do begin
          Title:=Entry; Title[1]:=UpCase(Title[1]);
          Add(Title,'@heading:\'+Entry); Add(Title+' (unnumbered)','@heading:\'+Entry+'*');
        end;
        for Entry in Names do Add(Entry,'@theorem:'+Entry);
        FParagraphStyles:=Styles;
      finally C.Items.EndUpdate; end;
    end;
  finally FUpdatingRibbon:=WasUpdating; Headings.Free; Names.Free; end;
  if BodyEditing then UpdateParagraphControl(FormulaEditor.CurrentParagraphStyle)
  else UpdateParagraphControl('@heading:');
end;

procedure TMainForm.RibbonChoice(Sender:TObject);
const Sizes:array[0..9] of string=('tiny','scriptsize','footnotesize','small','normalsize','large','Large','LARGE','huge','Huge');
      Families:array[0..2] of string=('\textrm','\textsf','\texttt');
var C:TComboBox; Ini:TIniFile; Value,Baseline,Command:string; SavedScroll,Index:Integer;
begin
  if FUpdatingRibbon or FApplyingSettings or FLoading then Exit;
  C:=TComboBox(Sender);
  if C.Tag=5 then begin
    if C.Text='Fit Width' then SetFitWidth else if C.Text='Fit Page' then SetFitPage
    else SetPreviewPercent(StrToIntDef(StringReplace(C.Text,'%','',[]),100));
    Exit;
  end;
  if C.Tag=4 then begin
    if (C.ItemIndex<0) or (C.ItemIndex=Ord(AppearanceMode)) then Exit;
    SetAppearance(TAppearanceMode(C.ItemIndex)); ApplyAppearance;
    Ini:=EditSettings;
    try WriteAppearance(Ini); Ini.UpdateFile; finally Ini.Free; end;
    Exit;
  end;
  FinishInput;
  if C.ItemIndex<0 then Exit;
  Index:=C.ItemIndex; Command:='';
  if (C.Tag=3) and (C.Items.Objects[Index]<>nil) then Command:=TMenuItem(C.Items.Objects[Index]).Hint;
  if not BodyEditing then EquationModeClick(nil);
  case C.Tag of
    1:FormulaEditor.SetTextFamily(Families[Index]);
    2:if Index<Length(Sizes) then FormulaEditor.SetTextSize('{\'+Sizes[Index]+' ')
      else begin
        if ChooseTextSize(Self,Value,Baseline) then
          FormulaEditor.SetTextSize('{\fontsize{'+Value+'}{'+Baseline+'}\selectfont ');
      end;
    3:begin
      if Command='' then Exit;
      SavedScroll:=Scroll.VertScrollBar.Position;
      try
        if Copy(Command,1,9)='@heading:' then FormulaEditor.SetHeading(Copy(Command,10,MaxInt))
        else FormulaEditor.SetTheoremEnvironment(Copy(Command,10,MaxInt));
      finally SetPreviewScroll(Scroll,Scroll.HorzScrollBar.Position,SavedScroll); end;
    end;
  end;
  RefreshFontControls;
  if BodyEditing and FormulaEditor.CanFocus then begin
    { A native dropdown may reactivate the form and focus its button after
      OnChange. Return that focus to the editor when the popup closes. }
    FClosingChoice:=nil;
    if not Active then begin FClosingChoice:=C; FStyleCommitTick:=GetTickCount64; end;
    FormulaEditor.SetFocus;
    Application.QueueAsyncCall(@RestoreRibbonEditFocus,PtrInt(C));
  end;
end;
procedure TMainForm.StyleChoiceEntered(Sender:TObject);
begin
  if Sender<>FClosingChoice then Exit;
  FClosingChoice:=nil;
  if GetTickCount64-FStyleCommitTick<750 then RestoreRibbonEditFocus(PtrInt(Sender));
end;
procedure TMainForm.RestoreRibbonEditFocus(Data:PtrInt);
begin
  if (csDestroying in ComponentState) or not Active or not BodyEditing then Exit;
  if (ActiveControl<>TWinControl(Data)) and (ActiveControl<>FormulaEditor) then Exit;
  if TComboBox(Data).DroppedDown then Exit;
  if FormulaEditor.CanFocus then FormulaEditor.SetFocus;
end;

function TMainForm.QuickActionControl(ID:Integer):TControl;
begin
  case ID of
    0:Result:=QuickSaveButton; 1:Result:=QuickUndoButton; 2:Result:=QuickRedoButton;
    3..6:Result:=TControl(FindComponent('QuickExtra'+IntToStr(ID-3)));
    else Result:=nil;
  end;
end;
{$I mainformquickaccess.inc}
procedure TMainForm.LayoutQuickAccess(Sender:TObject);
var X,I,ID,Needed,Available:Integer; C:TControl; Item:TMenuItem;
  procedure Place(B:TControl; Width:Integer);
  begin if B.Visible then begin B.SetBounds(X,3,Width,30); Inc(X,Width+2); end; end;
begin
  if csDestroying in ComponentState then Exit;
  X:=6;
  Available:=QuickAccessBar.ClientWidth;
  if FCommandSearchButton<>nil then Dec(Available,180);
  for I:=0 to QuickAccessBar.ControlCount-1 do QuickAccessBar.Controls[I].Visible:=False;
  FQuickMenu.Items.Clear;
  for I:=0 to FQuickOrder.Count-1 do begin
    ID:=StrToIntDef(FQuickOrder[I],-1); C:=QuickControl(FQuickOrder[I]); if (C=nil) or C.Visible then Continue;
    Needed:=34; if (ID=1) or (ID=2) then Inc(Needed,18);
    if X+Needed+52>Available then begin
      C.SetBounds(Max(0,Available-60),3,32,30);
      Item:=TMenuItem.Create(Self); Item.Caption:=C.Hint; Item.Hint:=FQuickOrder[I]; Item.Enabled:=C.Enabled;
      Item.OnClick:=@QuickOverflowClick; FQuickMenu.Items.Add(Item); Continue;
    end;
    C.Visible:=True; Place(C,32);
    if ID=1 then begin QuickUndoList.Visible:=True; Place(QuickUndoList,16); end;
    if ID=2 then begin QuickRedoList.Visible:=True; Place(QuickRedoList,16); end;
  end;
  FQuickOverflow.Visible:=FQuickMenu.Items.Count>0; Place(FQuickOverflow,24);
  TControl(FindComponent('QuickCustomize')).Visible:=True; Place(TControl(FindComponent('QuickCustomize')),24);
  if FCommandSearchButton<>nil then begin
    FCommandSearchButton.SetBounds(Max(0,Available),3,174,30); FCommandSearchButton.Visible:=True;
  end;
end;

procedure TMainForm.ConfigureQuickAccess(Sender:TObject);
var D:TQuickAccessForm; Ini:TIniFile; I:Integer;
begin
  D:=TQuickAccessForm.Create(Self);
  try
    for I:=0 to FQuickCatalog.Count-1 do D.AddCommand(FQuickCatalog[I],Copy(FQuickCatalog[I],8,MaxInt));
    D.LoadOrder(FQuickOrder); if D.ShowModal<>mrOK then Exit; D.GetOrder(FQuickOrder);
    Ini:=EditSettings;
    try Ini.WriteString('QuickAccess','Order',FQuickOrder.CommaText); Ini.UpdateFile;
    finally Ini.Free; end;
    LayoutQuickAccess; RefreshRibbonIcons(QuickAccessBar,True);
  finally D.Free; end;
end;
procedure TMainForm.SourceGripDown(Sender:TObject; Button:TMouseButton; Shift:TShiftState; X,Y:Integer);
begin
  if Button<>mbLeft then Exit;
  FSourceDragY:=Mouse.CursorPos.Y; FSourceDragHeight:=Editor.Height;
  SetCaptureControl(SourceGrip);
end;
procedure TMainForm.SourceGripMove(Sender:TObject; Shift:TShiftState; X,Y:Integer);
begin
  if GetCaptureControl<>SourceGrip then Exit;
  FSourceHeight:=Max(Editor.LineHeight*3+12,FSourceDragHeight+Mouse.CursorPos.Y-FSourceDragY);
  LayoutCards(nil);
end;
procedure TMainForm.SourceGripUp(Sender:TObject; Button:TMouseButton; Shift:TShiftState; X,Y:Integer);
begin SetCaptureControl(nil); end;
