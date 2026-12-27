{ SPDX-License-Identifier: GPL-3.0-or-later }
function ShortHistory(const S:string):string;
var I,N,Words:Integer; Space:Boolean; C:Char;
begin
  Result:=''; Words:=0; Space:=True; I:=1;
  while I<=Length(S) do begin
    C:=S[I]; N:=1;
    while (I+N<=Length(S)) and ((Byte(S[I+N]) and $C0)=$80) do Inc(N);
    if C in [' ',#9,#10,#13,'{','}','\','$'] then begin
      if not Space then begin Inc(Words); if Words>=4 then Break; Result:=Result+' '; end; Space:=True;
    end else begin Result:=Result+Copy(S,I,N); Space:=False; end;
    Inc(I,N);
    if UTF8Length(Result)>=28 then Break;
  end;
  Result:=Trim(Result);
end;
function DescribeChange(const Before,After:string):string;
var A,B,C:Integer; Added,Removed:string;
begin
  SourceDifference(Before,After,A,B,C); Inc(A);
  Added:=ShortHistory(Copy(After,A,C-A+1)); Removed:=ShortHistory(Copy(Before,A,B-A+1));
  if (Added='') and (Removed='') then Exit('Change spacing');
  if B<A then Result:='Insert '+Added else if C<A then Result:='Delete '+Removed else Result:='Replace '+Added;
end;
const
  GreekLetters='alpha beta gamma delta epsilon varepsilon zeta eta theta vartheta iota kappa lambda mu nu xi pi varpi rho varrho sigma varsigma tau upsilon phi varphi chi psi omega '+
    'Gamma Delta Theta Lambda Xi Pi Sigma Upsilon Phi Psi Omega';
  MathOperators='pm mp times div cdot cap cup setminus in notin subset subseteq supset supseteq leq geq neq approx sim equiv to mapsto leftarrow Rightarrow Leftrightarrow infty nabla partial forall exists emptyset sum prod int iint oint colon lVert rVert';
  MathAccents='\hat|\widehat|\reallywidehat|\bar|\overline|\underline|\vec|\dot|\ddot|\tilde|\widetilde|\breve|\check|\acute|\grave|\overbrace|\underbrace';

procedure TMainForm.SetupTools;
var I:Integer; M,Group,ReferencesMenu:TMenuItem; RefTab:TTabSheet; Ini:TIniFile;
  function MenuGroup(Parent:TMenuItem; const Caption:string):TMenuItem;
  begin
    Result:=TMenuItem.Create(Self); Result.Caption:=Caption; Parent.Add(Result);
  end;
  procedure Add(const Caption,Code:string);
  begin
    M:=MenuGroup(Group,Caption); M.Hint:=Code; M.OnClick:=@ToolCommandClick;
  end;
  procedure Symbols(const Title,Names:string);
  var Name:string;
  begin
    Group:=MenuGroup(NavigateMenu,Title);
    for Name in Names.Split([' ']) do Add(Name,'\'+Name);
  end;
begin
  RefTab:=TTabSheet.Create(Self); RefTab.PageControl:=Ribbon; RefTab.Caption:='References';
  ReferencesMenu:=MenuGroup(AppMenu.Items,'References');
  Group:=MenuGroup(ReferencesMenu,'Reference types');
  Add('Reference…','@ref'); Add('Equation reference…','@eqref'); Add('Named reference…','@autoref');
  Symbols('Greek letters',GreekLetters);
  Symbols('Operators and relations',MathOperators);
  Add('+','+'); Add('−','-'); Add('=','=');
  Symbols('Functions and limits',CommonMathFunctions);
  Group:=MenuGroup(NavigateMenu,'Commands');
  Add('Edit command name…','@rename'); M.ShortCut:=ShortCut(VK_F2,[]);
  Add('Custom command…','@custom');
  FractionMenuItem.Hint:='\frac'; RootMenuItem.Hint:='\sqrt';
  SuperscriptMenuItem.Hint:='^{}'; SubscriptMenuItem.Hint:='_{}';
  for I:=0 to SymbolsMenu.Count-1 do SymbolsMenu.Items[I].Hint:=QuickSymbols[SymbolsMenu.Items[I].Tag];
  FormatMenu.Caption:='F&ormat'; NavigateMenu.Caption:='E&quation';
  HistoryPopup:=TPopupMenu.Create(Self); HistoryPopup.Name:='EditHistoryPopup'; HistoryPopup.OnPopup:=@PrepareHistory;
  M:=TMenuItem.Create(Self); M.Caption:='Options…'; M.OnClick:=@PreferencesClick; FileMenu.Insert(FileMenu.Count-1,M);
  Group:=TMenuItem.Create(Self); Group.Caption:='&Help'; AppMenu.Items.Add(Group);
  M:=TMenuItem.Create(Self); M.Caption:='About PasTeX…'; M.OnClick:=@AboutClick; Group.Add(M);
  M:=TMenuItem.Create(Self); M.Caption:='Check environment and dependencies…'; M.OnClick:=@EnvironmentCheckClick; Group.Insert(0,M);
  M:=TMenuItem.Create(Self); M.Caption:='User guide and reference'; M.Hint:='user-guide.tex'; M.OnClick:=@GuideClick; Group.Insert(0,M);
  Ini:=TIniFile.Create(GetAppConfigFile(False));
  try
    SetAppearance(TAppearanceMode(EnsureRange(Ini.ReadInteger('Appearance','Mode',IfThen(Ini.ValueExists('Appearance','Dark'),Ord(Ini.ReadBool('Appearance','Dark',False)),2)),0,2)));
    ReadSourceHighlight(Ini);
    Editor.Font.Size:=EnsureRange(Ini.ReadInteger('Editor','FontSize',12),8,36);
    Editor.Font.Name:=NormalizeSourceFont(Ini.ReadString('Editor','FontName',DefaultSourceFont));
    FSourceFontPreference:=Editor.Font.Name;
    FPreviewPercent:=EnsureRange(Ini.ReadInteger('Appearance','PreviewScale',100),50,200);
    FFitWidth:=Ini.ReadBool('Appearance','FitWidth',False);
    FRealtimeCompile:=Ini.ReadBool('Preview','RealtimeCompile',True);
    SetDiagramPreviewEnabled(Ini.ReadBool('Preview','TeXDiagrams',True));
    SetDiagramBackend(TDiagramBackend(EnsureRange(Ini.ReadInteger('Preview','DiagramBackend',0),0,1)));
    FormulaEditor.PreviewZoom:=FPreviewPercent/100;
    I:=Engine.Items.IndexOf(Ini.ReadString('Compiler','Engine',Engine.Text)); if I>=0 then Engine.ItemIndex:=I;
    if Ini.ReadBool('Editor','WordWrap',True)<>SourceWrapMenuItem.Checked then SourceWrapClick(nil);
  finally Ini.Free; end;
  CheckPreviewTools; BuildRibbon;

  ApplyAppearance; QueuePreview;
end;

procedure TMainForm.RequirePackages(const Packages,Declaration:string);
var Model:TPreambleModel; P,I:Integer; PackageName,Value,Header:string;
begin
  Model:=TPreambleModel.Create;
  try
    Model.Load(Document.Preamble); P:=1;
    while P<=Length(Packages) do begin
      PackageName:=NextTeXListItem(Packages,P); if PackageName='' then Continue;
      I:=Model.PackageIndex(PackageName);
      if PackageName='xy' then begin
        Value:=''; if I>=0 then Value:=TPackageOption(Model.Packages[I]).Options;
        if TeXListContains(Value,'all') then Continue;
        if Trim(Value)<>'' then Value+=',';
        Model.SetPackage(PackageName,Value+'all');
      end else if I<0 then Model.SetPackage(PackageName,'');
    end;
    Header:=Model.Source;
    if Declaration<>'' then InsertSourceLines(Header,PreambleInsertionPoint(Header),Declaration);
    if Header=Document.Preamble then Exit;
    RecordVisualEdit; Document.Preamble:=Header; Modified:=True;
    FormulaEditor.SetContext(Header,DocumentDirectory,Engine.Text,'',False);
  finally Model.Free; end;
end;

procedure TMainForm.ToolCommandClick(Sender:TObject);
var History:TDocumentHistory;
begin
  FinishInput;
  if FPreambleEditing and (Sender is TMenuItem) and
    ((TMenuItem(Sender).Hint='@properties') or (TMenuItem(Sender).Hint='@command')) then begin PropertiesClick(Sender); Exit; end;
  if (Sender is TMenuItem) and (TMenuItem(Sender).Hint='@formulasource') then begin
    FormulaEditor.FormulaSourceMode:=not FormulaEditor.FormulaSourceMode;
    FormulaSourceButton.Down:=FormulaEditor.FormulaSourceMode; Exit;
  end;
  if (Sender is TMenuItem) and ((TMenuItem(Sender).Hint='@clearformat') or (TMenuItem(Sender).Hint='@comment')) then begin FormattingAction(Sender); Exit; end;
  if not BodyEditing then EquationModeClick(nil);
  if not BodyEditing then Exit;
  History:=Document.History; History.BeginAction;
  try ExecuteTool(Sender); finally History.EndAction; end;
end;

procedure TMainForm.ExecuteTool(Sender:TObject);
var Code,Value,S,L,R,SymbolPackage:string; Chosen:Boolean; D:TForm; Kind,LeftD,RightD:TComboBox;
    B:TButton; Lab:TLabel; I,J:Integer;
    Matrix:TMatrixDialog; Commands:TStringList; ColorDialog:TColorDialog; Bibliography:TBibliographyForm; Edited:TTeXDocument;
  procedure PrepareMathCommand(const Text:string; const RequiredPackage:string='');
  var P:Integer; Name,Packages,Declaration:string; Names:TStringList;
  begin
    P:=1; Name:=ReadTeXCommand(Text,P); Packages:=RequiredPackage;
    if Packages='' then Packages:=MathCommandPackages(Name);
    if Packages='' then Exit;
    Declaration:='';
    if (RequiredPackage='') or (Name='reallywidehat') then begin
      Names:=TStringList.Create;
      try
        Names.CaseSensitive:=True; FormulaEditor.MacroNames(Names);
        if Names.IndexOf('\'+Name)<0 then begin
          if Name='reallywidehat' then Declaration:=ReallyWideHatDefinition;
        end else if RequiredPackage='' then Exit;
      finally Names.Free; end;
    end;
    RequirePackages(Packages,Declaration);
  end;
  procedure LabelAt(const Caption:string; Y:Integer);
  begin Lab:=TLabel.Create(D); Lab.Parent:=D; Lab.Caption:=Caption; Lab.SetBounds(12,Y,125,24); end;
  function Choice(Y:Integer; const Choices:string):TComboBox;
  begin Result:=TComboBox.Create(D); Result.Parent:=D; Result.SetBounds(150,Y,170,28);
    Result.Style:=csDropDownList; Result.Items.Delimiter:=';'; Result.Items.StrictDelimiter:=True;
    Result.Items.DelimitedText:=Choices; Result.ItemIndex:=0; end;
  procedure Dialog;
  begin D:=TForm.CreateNew(Self); D.Caption:='Formula options'; D.Position:=poMainFormCenter; D.BorderStyle:=bsDialog;
    D.ClientWidth:=340; D.ClientHeight:=190;
    B:=TButton.Create(D); B.Parent:=D; B.SetBounds(160,145,78,30); B.Caption:='Insert'; B.Default:=True; B.ModalResult:=mrOK;
    B:=TButton.Create(D); B.Parent:=D; B.SetBounds(245,145,78,30); B.Caption:='Cancel'; B.Cancel:=True; B.ModalResult:=mrCancel;
  end;
begin
  if Sender is TMenuItem then Code:=TMenuItem(Sender).Hint
  else if TComponent(Sender).Tag=8 then Code:='@theorem' else Code:='@theoremtitle';
  if ObjectTool(Code) then begin if FormulaEditor.CanFocus then FormulaEditor.SetFocus; Exit; end;
  if (Code<>'') and (Code[1]<>'@') and not FormulaEditor.MathActive then FormulaEditor.SetFormulaKind('inline',False);
  PrepareMathCommand(Code);
  if Copy(Code,1,6)='@grid:' then FormulaEditor.EditGrid(StrToIntDef(Copy(Code,7,MaxInt),-1))
  else if (Code='@symbols') or (Code='@arrows') or (Code='@functions') then begin
    Commands:=TStringList.Create;
    try
      if Code='@arrows' then TeXArrowNames(Commands)
      else if Code='@functions' then MathCommandNames(CommonMathFunctions,Commands)
      else begin
        MathCommandNames(GreekLetters+' '+MathOperators+' '+CommonMathFunctions,Commands);
        Commands.Add('+'); Commands.Add('-'); Commands.Add('=');
      end;
      SymbolPackage:='';
      if Code='@symbols' then Chosen:=ChooseInstalledSymbol(Self,Commands,Value,SymbolPackage)
      else Chosen:=ChooseSymbol(Self,Commands,Value,Code='@arrows');
      if Chosen then begin
        if not FormulaEditor.MathActive then FormulaEditor.SetFormulaKind('inline',False);
        PrepareMathCommand(Value,SymbolPackage);
        FormulaEditor.InsertCommand(Value);
      end;
    finally Commands.Free; end;
  end else if Code='@mathcommand' then begin
    Value:='\operatorname{}';
    if EditCommandDialog(Self,Value,'Insert math command') then begin
      if not FormulaEditor.MathActive then FormulaEditor.SetFormulaKind('inline',False);
      PrepareMathCommand(Value); FormulaEditor.InsertCommand(Value);
    end;
  end else if Code='@nroot' then begin
    if not FormulaEditor.MathActive then FormulaEditor.SetFormulaKind('inline',False);
    FormulaEditor.InsertTeX('\sqrt[]{}');
  end else if Copy(Code,1,5)='@new:' then begin
    Value:=Copy(Code,6,MaxInt);
    if Value='gathered' then begin
      if not FormulaEditor.MathActive then FormulaEditor.SetFormulaKind('display',True);
      FormulaEditor.InsertTeX('\begin{gathered} \\ \end{gathered}');
    end else FormulaEditor.SetFormulaKind(Value,True);
  end else if Copy(Code,1,9)='@bodyenv:' then begin
    Value:=Copy(Code,10,MaxInt); FormulaEditor.SetParagraphAlignment(Value);
  end else if Code='@appendix' then begin
    if FormulaEditor.MathActive then begin StatusText:='Place the caret outside an equation to start appendices.'; Exit; end;
    FormulaEditor.InsertBody(LineEnding+LineEnding+'\appendix'+LineEnding+LineEnding,Length(LineEnding)*4+Length('\appendix'));
  end else if Copy(Code,1,12)='@bodyinsert:' then begin
    if FormulaEditor.MathActive then begin StatusText:='Place the caret outside an equation to insert a text environment.'; Exit; end;
    Value:=Copy(Code,13,MaxInt);
    if Value='proof' then RequirePackages('amsthm');
    FormulaEditor.WrapSelection('\begin{'+Value+'}'+LineEnding,LineEnding+'\end{'+Value+'}');
  end else if Code='@textcolor:default' then FormulaEditor.SetTextColor('')
  else if (Code='@textcolor') or (Copy(Code,1,12)='@namedcolor:') then begin
    if FormulaEditor.MathActive then Exit;
    if Code='@textcolor' then begin
      ColorDialog:=TColorDialog.Create(Self);
      try
        if not ColorDialog.Execute then Exit;
        J:=ColorToRGB(ColorDialog.Color);
        Value:=IntToHex(J and 255,2)+IntToHex((J shr 8) and 255,2)+IntToHex((J shr 16) and 255,2);
      finally ColorDialog.Free; end;
    end else if Code='@namedcolor:' then begin
      Commands:=TStringList.Create;
      try
        DocumentPalette(FormulaEditor.ColorContext).ListNames(Commands,False);
        I:=SearchEntry('Document colors',Commands,-1); if I<0 then Exit;
        Value:=Commands[I];
      finally Commands.Free; end;
    end else Value:=Copy(Code,13,MaxInt);
    S:=FormulaEditor.Formula;
    FormulaEditor.SetTextColor(Value,Code<>'@textcolor');
    if FormulaEditor.Formula<>S then RequirePackages('xcolor');
  end else if Code='@properties' then PropertiesClick(Sender)
  else if Code='@command' then begin
    Value:=CurrentVisualEditor.CurrentCommandSource;
    if Value='' then begin MessageDlg('Edit command','Place the caret inside a command first.',mtInformation,[mbOK],0); Exit; end;
    if EditCommandDialog(Self,Value) then CurrentVisualEditor.ReplaceCurrentCommand(Value);
  end else if (Code='@citation') or (Code='@bibcite') then begin
    Dialog;
    try
      D.Caption:='Insert citation'; LabelAt('Citation type',14);
      if Code='@bibcite' then Kind:=Choice(10,'cite;citep;citet;autocite;parencite')
      else Kind:=Choice(10,'ref;eqref;autoref;pageref;nameref');
      LabelAt('Target label / key',54); LeftD:=Choice(50,''); LeftD.Style:=csDropDown;
      if Code='@citation' then FormulaEditor.LabelNames(LeftD.Items)
      else FormulaEditor.CitationNames(LeftD.Items);
      LeftD.ItemIndex:=-1; ApplyTheme(D);
      if D.ShowModal=mrOK then FormulaEditor.InsertAnnotation(Kind.Text,LeftD.Text);
    finally D.Free; end;
  end else if Copy(Code,1,6)='@list:' then begin
    Value:=Copy(Code,7,MaxInt); FormulaEditor.WrapSelection('\begin{'+Value+'}'+LineEnding+'\item ',LineEnding+'\end{'+Value+'}');
  end else if (Code='@bibliography') or (Code='@bibliographyinsert') then begin
    Bibliography:=TBibliographyForm.Create(Self);
    try
      Bibliography.Load(Document.Source,DocumentDirectory);
      if Document.PreambleOnly and (Bibliography.Backend.ItemIndex=0) then begin
        Bibliography.Backend.ItemIndex:=1; Bibliography.Backend.OnChange(Bibliography.Backend);
      end;
      if (Code='@bibliography') or not Bibliography.Configured then
        if Bibliography.ShowModal<>mrOK then Exit;
      Edited:=TTeXDocument.Create;
      try
        Edited.Assign(Document);
        try J:=Bibliography.Apply(Edited,ActiveBlock+1,Code='@bibliographyinsert');
        except on E:Exception do begin MessageDlg('Bibliography',E.Message,mtError,[mbOK],0); Exit; end; end;
        if (Document.Preamble=Edited.Preamble) and Document.Blocks.Equals(Edited.Blocks) then Exit;
        RecordVisualEdit; Document.Assign(Edited);
      finally Edited.Free; end;
      Modified:=True; BuildCards; EditBlock(J); UpdateTitle; QueuePreview;
    finally Bibliography.Free; end;
  end else if Code='@editref' then FormulaEditor.EditAnnotation
  else if Code='@theoremtitle' then FormulaEditor.EditTheoremTitle
  else if Code='@theorem' then begin
    Dialog;
    try
      D.Caption:='Insert theorem'; LabelAt('Environment',14); Kind:=Choice(10,'');
      FormulaEditor.TheoremNames(Kind.Items);
      if Kind.Items.Count=0 then Kind.Items.Add('theorem');
      Kind.Items.Add('proof'); Kind.ItemIndex:=0; ApplyTheme(D);
      if D.ShowModal<>mrOK then Exit;
      Value:=Kind.Text; S:=''; FormulaEditor.TheoremNames(Kind.Items);
      if (Value<>'proof') and (Kind.Items.IndexOf(Value)<0) then S:='\newtheorem{'+Value+'}{Theorem}'+LineEnding;
      RequirePackages('amsthm',S);
      FormulaEditor.WrapSelection('\begin{'+Value+'}'+LineEnding,LineEnding+'\end{'+Value+'}');
    finally D.Free; end;
  end else if Code='@matrix' then begin
    Matrix:=TMatrixDialog.Create(Self);
    try
      if Matrix.ShowModal<>mrOK then Exit;
      Value:=Matrix.TeX; PrepareMathCommand(Value,Matrix.RequiredPackage);
      if not FormulaEditor.MathActive then FormulaEditor.SetFormulaKind('inline',False);
      FormulaEditor.InsertTeX(Value);
    finally Matrix.Free; end;
  end else if Code='@delimiters' then begin
    Dialog;
    try
      LabelAt('Opening delimiter',14); LeftD:=Choice(10,'(;[;\{;|;\|;\langle;.;\lfloor;\lceil');
      LabelAt('Closing delimiter',54); RightD:=Choice(50,');];\};|;\|;\rangle;.;\rfloor;\rceil');
      ApplyTheme(D); if D.ShowModal<>mrOK then Exit;
      L:='\left'+LeftD.Text; R:='\right'+RightD.Text;
      if not FormulaEditor.MathActive then FormulaEditor.SetFormulaKind('inline',False);
      FormulaEditor.WrapSelection(L+' ',R);
    finally D.Free; end;
  end else if Copy(Code,1,5)='@env:' then begin
    Value:=Copy(Code,6,MaxInt);
    if Value='gathered' then FormulaEditor.InsertTeX('\begin{gathered} \\ \end{gathered}')
    else if (Value='aligned') or (Value='cases') then FormulaEditor.InsertTeX('\begin{'+Value+'} & \\ & \end{'+Value+'}')
    else FormulaEditor.SetFormulaKind(Value,False);
  end else if Code='@inline' then FormulaEditor.SetFormulaKind('inline',False)
  else if Code='@display' then FormulaEditor.SetFormulaKind('display',False)
  else if Code='@rename' then begin
    Value:=FormulaEditor.CurrentCommandName;
    if InputQuery('Edit command','Command name (arguments are preserved):',Value) then FormulaEditor.RenameCommand(Value);
  end else if Code='@custom' then begin
    Value:='\'; if InputQuery('Insert command','LaTeX command:',Value) then FormulaEditor.InsertCommand(Value);
  end else if (Code<>'') and (Code[1]='@') then begin
    Value:=''; S:=Copy(Code,2,MaxInt);
    Dialog;
    try
      D.Caption:='Insert '+S; LabelAt('Label or tag',14);
      Kind:=Choice(10,''); Kind.Style:=csDropDown;
      if (S='ref') or (S='eqref') or (S='autoref') then FormulaEditor.LabelNames(Kind.Items);
      Kind.ItemIndex:=-1; Kind.Text:=''; ApplyTheme(D);
      if D.ShowModal=mrOK then FormulaEditor.InsertAnnotation(S,Kind.Text);
    finally D.Free; end;
  end else if (Pos('\math',Code)=1) or (Pos('|'+Code+'|','|'+MathAccents+'|')>0) then
    FormulaEditor.WrapSelection(Code+'{','}')
  else if (Code='^{}') or (Code='_{}') then FormulaEditor.WrapSelection(Copy(Code,1,2),'}')
  else if (Length(Code)>1) and (Code[1]='\') then FormulaEditor.InsertCommand(Code)
  else FormulaEditor.InsertTeX(Code);
  if FormulaEditor.CanFocus then FormulaEditor.SetFocus;
end;

function DescribeEdit(Before,After:TDocumentSnapshot):string;
var I,OldEnd,NewEnd:Integer; OldText,NewText:string;
begin
  I:=0; OldEnd:=Before.Count; NewEnd:=After.Count;
  while (I<OldEnd) and (I<NewEnd) and (Before.Blocks[I]=After.Blocks[I]) do Inc(I);
  if (I=OldEnd) and (I=NewEnd) then begin
    if Before.Preamble<>After.Preamble then Exit('Preamble: '+DescribeChange(Before.Preamble,After.Preamble));
    Exit('Document settings');
  end;
  while (OldEnd>I) and (NewEnd>I) and (Before.Blocks[OldEnd-1]=After.Blocks[NewEnd-1]) do begin
    Dec(OldEnd); Dec(NewEnd);
  end;
  OldText:=''; NewText:='';
  if I<OldEnd then OldText:=Before.Blocks[I];
  if I<NewEnd then NewText:=After.Blocks[I];
  Result:=DescribeChange(OldText,NewText);
end;

procedure TMainForm.UpdateHistoryControls;
var Source:TSynEdit; UndoAvailable,RedoAvailable:Boolean;
begin
  if (QuickUndoList=nil) or (Document=nil) or (csDestroying in ComponentState) then Exit;
  Source:=HistorySource;
  if Source<>nil then begin
    UndoAvailable:=not Source.ReadOnly and Source.CanUndo;
    RedoAvailable:=not Source.ReadOnly and Source.CanRedo;
  end else begin
    UndoAvailable:=Document.History.Count(True)>0; RedoAvailable:=Document.History.Count(False)>0;
  end;
  QuickUndoButton.Enabled:=UndoAvailable; QuickUndoList.Enabled:=UndoAvailable; UndoMenuItem.Enabled:=UndoAvailable;
  QuickRedoButton.Enabled:=RedoAvailable; QuickRedoList.Enabled:=RedoAvailable; RedoMenuItem.Enabled:=RedoAvailable;
end;

procedure TMainForm.PrepareHistory(Sender:TObject);
var I,N:Integer; M:TMenuItem; Source:TSynEdit; Buffer:TSynEditStringList; Undoing:Boolean;
    PriorDoc,Current,Latest:TDocumentSnapshot; CaptionText:string;
begin
  HistoryPopup.Items.Clear;
  Undoing:=HistoryPopup.Tag=0; Source:=HistorySource;
  if Source<>nil then begin
    Buffer:=TSynEditStringList(TSourceEditorAccess(Source).GetTextBuffer);
    if Undoing then N:=Buffer.UndoList.RealCount else N:=Buffer.RedoList.RealCount;
  end else N:=Document.History.Count(Undoing);
  if N=0 then Exit;
  Latest:=nil;
  if Source=nil then Latest:=TDocumentSnapshot.Create(Document,Document.History.Previous(Undoing,1),0,0);
  try
    Current:=Latest;
    for I:=1 to Min(30,N) do begin
      if Source<>nil then CaptionText:='Source edit '+IntToStr(I)
      else begin
        PriorDoc:=Document.History.Previous(Undoing,I);
        if Undoing then CaptionText:=DescribeEdit(PriorDoc,Current) else CaptionText:=DescribeEdit(Current,PriorDoc);
        Current:=PriorDoc;
      end;
      M:=TMenuItem.Create(HistoryPopup); M.Caption:=IntToStr(I)+'. '+StringReplace(CaptionText,'&','&&',[rfReplaceAll]);
      if Undoing then M.Tag:=I else M.Tag:=-I;
      M.OnClick:=@HistoryItemClick; HistoryPopup.Items.Add(M);
    end;
  finally Latest.Free; end;
end;

procedure TMainForm.HistoryClick(Sender:TObject);
var P:TPoint;
begin
  FinishInput;
  HistoryPopup.Tag:=TComponent(Sender).Tag;
  P:=TControl(Sender).ClientToScreen(Point(0,TControl(Sender).Height)); HistoryPopup.PopUp(P.X,P.Y);
end;
procedure TMainForm.HistoryItemClick(Sender:TObject);
begin NavigateHistory(TComponent(Sender).Tag>0,Abs(TComponent(Sender).Tag)); end;
procedure TMainForm.ApplyAppearance;
var I:Integer; WasUpdating:Boolean;
begin
  ApplyTheme(Self); FStatusTextWidth:=0;
  if FPagedView<>nil then begin ApplyTheme(FPagedView); FPagedView.Invalidate; end;
  for I:=0 to Screen.FormCount-1 do if (Screen.Forms[I]<>Self) and (Screen.Forms[I]<>FFullSource) then ApplyTheme(Screen.Forms[I]);
  Scroll.Color:=PaperColor; FormulaBox.Color:=PaperColor;
  if FBodySeparator<>nil then FBodySeparator.Color:=PaperColor;
  if FPreambleToggle<>nil then FPreambleToggle.Color:=PaperColor;
  if FPreamblePanel<>nil then FPreamblePanel.Color:=PaperColor;
  ApplySourceStyle(WrappedEditor); ApplySourceStyle(PlainEditor);
  if FFullSource<>nil then FFullSource.ApplyAppearance(FSourceFontPreference,Editor.Font.Size);
  for I:=0 to High(Cards) do if Cards[I].Panel<>nil then begin
    Cards[I].Panel.Color:=PaperColor; Cards[I].Image.Invalidate;
  end;
  RefreshRibbonIcons(Ribbon); RefreshRibbonIcons(QuickAccessBar,True);
  RefreshRibbonIcons(Status);
  if SourceTools<>nil then begin ApplyTheme(SourceTools); RefreshRibbonIcons(SourceTools); end;
  FormulaEditor.Invalidate;
  if PreambleEditor<>nil then PreambleEditor.Invalidate;
  WasUpdating:=FUpdatingRibbon; FUpdatingRibbon:=True;
  try
  if AppearanceChoice<>nil then AppearanceChoice.ItemIndex:=Ord(AppearanceMode);
  SelectZoom(ZoomChoice,FPreviewPercent);
  FUpdatingZoom:=True;
  try StatusZoom.Position:=PreviewScalePercent; StatusZoomLabel.Caption:=IntToStr(PreviewScalePercent)+'%';
  finally FUpdatingZoom:=False; end;
  finally FUpdatingRibbon:=WasUpdating; end;
end;
procedure TMainForm.PreferencesClick(Sender:TObject);
var D:TSettingsForm;
begin
  FinishInput;
  D:=TSettingsForm.Create(Self);
  try
    D.Appearance.ItemIndex:=Ord(AppearanceMode); D.SourceWrap.Checked:=SourceWrapMenuItem.Checked;
    D.SourceSize.Value:=Editor.Font.Size; D.DefaultEngine.ItemIndex:=D.DefaultEngine.Items.IndexOf(Engine.Text);
    D.SourceFont.Text:=FSourceFontPreference;
    D.RealtimeCompile.Checked:=FRealtimeCompile;
    SelectZoom(D.PreviewScale,FPreviewPercent);
    if (Sender is TControl) and (TControl(Sender).Name='SourceSettingsButton') then D.Pages.ActivePage:=D.SourceTab;
    D.OnApply:=@ApplySettings; ApplyTheme(D); D.ShowModal;
  finally D.Free; end;
end;
procedure TMainForm.ApplySettings(Sender:TObject);
var D:TSettingsForm; Ini:TIniFile; OldEngine:string; Size:Integer; OldBuildSteps,OldRealtime:Boolean; Anchor:TPreviewAnchor;
begin
  if FApplyingSettings or FLoading then Exit;
  FApplyingSettings:=True;
  try
  D:=TSettingsForm(Sender); Size:=EnsureRange(D.SourceSize.Value,8,36);
  OldBuildSteps:=ExtensionBuildEnabled;
  Anchor:=CapturePreviewAnchor;
  OldRealtime:=FRealtimeCompile; FRealtimeCompile:=D.RealtimeCompile.Checked;
  if OldRealtime<>FRealtimeCompile then FManualPreview:=False;
  if OldRealtime and not FRealtimeCompile then ClearCompiledPreviews;
  SourceHighlight:=D.Highlighting;
  SetDiagramPreviewEnabled(D.DiagramBackend.Checked);
  SetDiagramBackend(TDiagramBackend(EnsureRange(D.DiagramRenderer.ItemIndex,0,1)));
  SetAppearance(TAppearanceMode(EnsureRange(D.Appearance.ItemIndex,0,2)));
  if D.SourceWrap.Checked<>SourceWrapMenuItem.Checked then SourceWrapClick(nil);
  WrappedEditor.ParentFont:=False; WrappedEditor.Font.Size:=Size;
  if D.SourceFont.Text<>'' then FSourceFontPreference:=NormalizeSourceFont(D.SourceFont.Text);
  UpdateSourceFonts;
  if D.PreviewScale.Text='Fit Width' then SetFitWidth(False)
  else if D.PreviewScale.Text='Fit Page' then SetFitPage
  else if D.PreviewScale.ItemIndex>=0 then SetPreviewPercent(StrToIntDef(StringReplace(D.PreviewScale.Items[D.PreviewScale.ItemIndex],'%','',[]),100),False);
  if PlainEditor<>nil then begin PlainEditor.ParentFont:=False; PlainEditor.Font.Size:=Size; PlainEditor.Font.Name:=WrappedEditor.Font.Name; end;
  OldEngine:=Engine.Text;
  if (D.DefaultEngine.ItemIndex>=0) and (D.DefaultEngine.ItemIndex<D.DefaultEngine.Items.Count) then
    Engine.ItemIndex:=Engine.Items.IndexOf(D.DefaultEngine.Items[D.DefaultEngine.ItemIndex]);
  ApplyAppearance; ApplyTheme(D); LayoutCards(nil);
  ForceDirectories(ExtractFileDir(GetAppConfigFile(False)));
  Ini:=TIniFile.Create(GetAppConfigFile(False));
  try
    WriteSourceHighlight(Ini);
    Ini.WriteInteger('Appearance','Mode',Ord(AppearanceMode)); Ini.WriteBool('Appearance','Dark',UITheme.DarkMode); Ini.WriteBool('Editor','WordWrap',SourceWrapMenuItem.Checked);
    Ini.WriteInteger('Appearance','PreviewScale',FPreviewPercent);
    Ini.WriteBool('Appearance','FitWidth',FFitWidth);
    Ini.WriteString('Editor','FontName',FSourceFontPreference);
    Ini.WriteInteger('Editor','FontSize',Size); Ini.WriteString('Compiler','Engine',Engine.Text);
    Ini.WriteBool('Compiler','ExtensionSteps',D.ExtensionSteps.Checked);
    Ini.WriteBool('Preview','TeXDiagrams',DiagramPreviewEnabled);
    Ini.WriteBool('Preview','RealtimeCompile',FRealtimeCompile);
    Ini.WriteInteger('Preview','DiagramBackend',Ord(SelectedDiagramBackend));
  finally Ini.Free; end;
  if (OldEngine<>Engine.Text) or D.CompilerCommandChanged or (OldBuildSteps<>D.ExtensionSteps.Checked) then begin D.CompilerCommandChanged:=False; EngineChanged(nil); end;
  if OldRealtime<>FRealtimeCompile then begin QueuePreview; RestorePreviewAnchor(Anchor); end;
  finally FApplyingSettings:=False; end;
end;
procedure TMainForm.SelectZoom(Choice:TComboBox; Percent:Integer);
var Index:Integer; ScaleText,Options:string;
begin
  if Choice=nil then Exit;
  Options:='Fit Width'+LineEnding;
  if FPagedView<>nil then Options:=Options+'Fit Page'+LineEnding;
  Options:=Options+'100%'+LineEnding+'50%'+LineEnding+'75%'+LineEnding+'125%'+LineEnding+'150%'+LineEnding+'200%'+LineEnding;
  if Choice.Items.Text<>Options then Choice.Items.Text:=Options;
  Choice.Style:=csDropDown; Choice.ReadOnly:=True;
  if FFitPage and (FPagedView<>nil) then ScaleText:='Fit Page'
  else if FFitWidth then ScaleText:='Fit Width' else ScaleText:=IntToStr(Percent)+'%';
  Index:=Choice.Items.IndexOf(ScaleText);
  Choice.ItemIndex:=Index; Choice.Text:=ScaleText;
end;
procedure TMainForm.SetPreviewPercent(Percent:Integer; SaveSetting:Boolean);
var OldPercent:Integer; Ini:TIniFile; WasUpdating,WasFit:Boolean;
begin
  Percent:=EnsureRange(Percent,50,200); OldPercent:=PreviewScalePercent; WasFit:=FFitWidth or FFitPage; FFitWidth:=False; FFitPage:=False;
  FUpdatingZoom:=True; WasUpdating:=FUpdatingRibbon; FUpdatingRibbon:=True;
  try
    StatusZoom.Position:=Percent; StatusZoomLabel.Caption:=IntToStr(Percent)+'%';
    SelectZoom(ZoomChoice,Percent);
    if (Percent=OldPercent) and not WasFit then Exit;
    FPreviewPercent:=Percent;
    if FSplitView<>nil then FSplitView.Preview.Zoom(Percent,False);
    if FPagedView<>nil then FPagedView.SetZoom(Percent,False);
    if FPagedView=nil then FormulaEditor.PreviewZoom:=Percent/100; LayoutCards(nil);
    if SaveSetting then begin
      ForceDirectories(ExtractFileDir(GetAppConfigFile(False))); Ini:=TIniFile.Create(GetAppConfigFile(False));
      try Ini.WriteInteger('Appearance','PreviewScale',Percent); Ini.WriteBool('Appearance','FitWidth',False); finally Ini.Free; end;
    end;
  finally FUpdatingZoom:=False; FUpdatingRibbon:=WasUpdating; end;
end;
function TMainForm.PreviewScalePercent:Integer;
begin
  if FSplitView<>nil then Exit(FSplitView.Preview.ScalePercent);
  if FPagedView<>nil then Exit(FPagedView.ScalePercent);
  Result:=FPreviewPercent;
  if FFitWidth then Result:=Max(1,Round((PreviewLayoutWidth(Scroll)-88)*100/Max(1,PreviewContentWidth)));
end;
function TMainForm.PreviewContentWidth:Integer;
var LeftPoints,RightPoints:Double;
begin
  if FPreviewMarginRevision<>Revision then begin
    DocumentMarginExtent(FEffectivePreamble+Document.Blocks.Text,LeftPoints,RightPoints);
    FPreviewMarginLeft:=Ceil(LeftPoints*120/72.27); FPreviewMarginRight:=Ceil(RightPoints*120/72.27); FPreviewMarginRevision:=Revision;
  end;
  Result:=DocumentPreviewWidth(FEffectivePreamble)+FPreviewMarginLeft+FPreviewMarginRight;
end;
procedure TMainForm.SetFitPage;
var WasUpdating:Boolean;
begin
  if FPagedView=nil then Exit;
  WasUpdating:=FUpdatingRibbon; FUpdatingRibbon:=True;
  try
    FFitPage:=True; FFitWidth:=False; FPagedView.SetZoom(FPreviewPercent,False,True);
    SelectZoom(ZoomChoice,FPreviewPercent);
  finally FUpdatingRibbon:=WasUpdating; end;
end;
procedure TMainForm.SetFitWidth(SaveSetting:Boolean);
var Ini:TIniFile; WasUpdating:Boolean;
begin
  WasUpdating:=FUpdatingRibbon; FUpdatingRibbon:=True; FFitWidth:=True; FFitPage:=False;
  try
    SelectZoom(ZoomChoice,FPreviewPercent); LayoutCards(nil);
    if FSplitView<>nil then FSplitView.Preview.Zoom(FPreviewPercent,True);
    if FPagedView<>nil then FPagedView.SetZoom(FPreviewPercent,True);
    SetPreviewScroll(Scroll,0,Scroll.VertScrollBar.Position);
  finally FUpdatingRibbon:=WasUpdating; end;
  if SaveSetting then begin
    ForceDirectories(ExtractFileDir(GetAppConfigFile(False))); Ini:=TIniFile.Create(GetAppConfigFile(False));
    try Ini.WriteBool('Appearance','FitWidth',True); finally Ini.Free; end;
  end;
end;
procedure TMainForm.StatusZoomChanged(Sender:TObject);
begin
  if FUpdatingZoom or FLoading or (FormulaEditor=nil) then Exit;
  SetPreviewPercent(StatusZoom.Position);
end;
procedure TMainForm.AboutClick(Sender:TObject);
var D:TAboutForm;
begin D:=TAboutForm.Create(Self); try ApplyTheme(D); D.ShowModal; finally D.Free; end; end;
procedure TMainForm.EnvironmentCheckClick(Sender:TObject);
var D:TEnvironmentCheckForm; Catalog:TEditorAddons;
begin
  Catalog:=TEditorAddons.Create(True); D:=TEnvironmentCheckForm.Create(Self);
  try Catalog.Load; D.Engine:=Engine.Text; D.Directory:=DocumentDirectory; D.Addons:=Catalog; D.RefreshClick(nil); D.ShowModal;
  finally D.Free; Catalog.Free; end;
end;
procedure TMainForm.PropertiesClick(Sender:TObject);
var Visual:TMathEditor; Definition:TDefinitionForm; Value,Command,Code:string;
begin
  FinishInput;
  Visual:=CurrentVisualEditor; if Visual=nil then Exit;
  if Visual.EditingDefinition then begin
    Definition:=TDefinitionForm.Create(Self);
    try Definition.LoadSource(Visual.CurrentDefinitionSource); if Definition.ShowModal=mrOK then Visual.ReplaceDefinition(Definition.Source);
    finally Definition.Free; end; Exit;
  end;
  Command:=Visual.CurrentCommandName; Code:='';
  if Command='includegraphics' then Code:='@figureedit'
  else if Command='includepdf' then Code:='@pdfedit'
  else if (Command='') or (Command='begin') or (Command='end') then begin
    if Visual.CurrentDiagramSource<>'' then Code:='@diagramedit'
    else if Visual.CurrentEnvironmentSource<>'' then Code:='@environmentoptions';
  end;
  if Code<>'' then begin ObjectTool(Code); Exit; end;
  Value:=Visual.CurrentCommandSource;
  if (Value<>'') and EditCommandDialog(Self,Value) then Visual.ReplaceCurrentCommand(Value);
end;
procedure TMainForm.DocumentInfoClick(Sender:TObject);
var D:TDocumentInfoForm;
begin
  FinishInput;
  D:=TDocumentInfoForm.Create(Self);
  try D.Load(Document,FileName,Engine.Text,Modified); D.ShowModal; finally D.Free; end;
end;

constructor TSourceParagraph.Create(const Text,Header,Directory:string; Registry:TMacroRegistry);
begin
  inherited Create(Text,Registry);
  Styles:=TTeXStyles.Create; Styles.Load(Header,Directory,Registry);
  Base:=InitialTextStyle(Header,Directory,Registry.Engine,Registry);
end;
destructor TSourceParagraph.Destroy;
begin Styles.Free; inherited Destroy; end;

procedure TMainForm.SourceSelectionChanged(Sender:TObject; Changes:TSynStatusChanges);
var Current:TMathNode; A,B,Anchor,Caret:Integer;
    InEquation,InTable,InTheorem,InFigure:Boolean; Header,Directory,Content,Style:string;
    Selection:TTeXTextSelection;
  procedure ContextAt(N:TMathNode);
  var J,Start:Integer;
  begin
    Start:=N.SourceOffset-Length(N.Prefix);
    if (Caret<Start) or (Caret>Start+N.SourceLength) then Exit;
    InTable:=InTable or (N.Kind=mkTable) or ((N.Kind=mkEnvironment) and ((N.Text='table') or (N.Text='table*')));
    InEquation:=InEquation or (N.Kind=mkFormula);
    InTheorem:=InTheorem or ((N.Kind=mkEnvironment) and ((N.Text='proof') or FSelectionRegistry.IsTheorem(N.Text)));
    InFigure:=InFigure or IsFigureNode(N);
    for J:=0 to N.Children.Count-1 do ContextAt(TMathNode(N.Children[J]));
  end;
begin
  if FLoading or not Editor.Visible or FPreambleEditing then Exit;
  if PluginSourceActive then begin FSourceCommandPath:=''; UpdateStatusBar; Exit; end;
  { Scrolling and native allocation also report status changes. Explicit
    callers use [] when the editor or document context has been replaced. }
  if (Changes<>[]) and (Changes*[scCaretX,scCaretY,scSelection,scModified]=[]) then Exit;
  SyncFullSource;
  ReadEditorSelection(Editor,Anchor,Caret); A:=Min(Anchor,Caret); B:=Max(Anchor,Caret);
  Directory:=DocumentDirectory; LoadSelectionContext(Directory);
  Content:=Editor.Text;
  if (Changes=[]) or (FSourceParagraph=nil) or (Content<>FSourceParagraph.Content) then begin
    FreeAndNil(FSourceParagraph);
    Header:=FEffectivePreamble+FProjectBefore+Copy(FSelectionContext.Source,Length(Document.Preamble)+1,
      Document.SourceOffset(ActiveBlock,0)-Length(Document.Preamble));
    try FSourceParagraph:=TSourceParagraph.Create(Content,Header,Directory,FSelectionRegistry);
    except FSourceCommandPath:=''; UpdateStatusBar; Exit; end;
  end;
  InEquation:=False; InTable:=False; InTheorem:=False; InFigure:=False;
  ContextAt(FSourceParagraph.Root);
  Current:=FSourceParagraph.FieldAt(Caret);
  Selection:=QueryTextSelectionStyle(FSourceParagraph.Fields,Current,A,B,
    FSourceParagraph.Base,FSourceParagraph.Styles,FSelectionContext,Directory,nil,True);
  Style:=ParagraphStyleName(Current,FSelectionRegistry);
  FSourceCommandPath:=CommandPath(Current);
  UpdateFontControls(Selection); UpdateParagraphControl(Style);
  UpdateContextTabs(InEquation,InTable,InTheorem,False,InFigure); UpdateStatusBar;
end;

procedure TMainForm.ContextEditClick(Sender:TObject);
var Visual:TMathEditor; P:TPoint; Bounds:TRect; CommandName:string;
begin
  FinishInput;
  Visual:=CurrentVisualEditor; P:=Visual.CaretPoint;
  if Visual.CommandContext(CommandName,Bounds) then P:=Bounds.CenterPoint;
  case TComponent(Sender).Tag of
    1:Visual.EditSpaceAt(P.X,P.Y);
    2:Visual.EditInputAt(P.X,P.Y);
    3:GeneratedAction(Visual,Visual.Formula,-1,True);
  end;
end;

procedure TMainForm.ContextPopup(Sender:TObject);
var Item,MenuParent:TMenuItem; Visual:TMathEditor;
    Editing,Selected,Math,Table,Theorem,Generated,Properties:Boolean;
    Command,Environment,Source,Units:string; A,B:Integer; SpaceWidth:Double; Rule:TTeXRule;
  procedure Add(const Caption:string; Handler:TNotifyEvent; Tag:Integer=0; const Code:string='');
  begin
    Item:=TMenuItem.Create(EditPopup); Item.Caption:=Caption; Item.OnClick:=Handler;
    Item.Tag:=Tag; Item.Hint:=Code; MenuParent.Add(Item);
  end;
  procedure Separator;
  begin
    if (MenuParent.Count>0) and (MenuParent.Items[MenuParent.Count-1].Caption<>'-') then Add('-',nil);
  end;
  procedure Tool(const Caption,Code:string);
  begin Add(Caption,@ToolCommandClick,0,Code); end;
  procedure PropertyTool(const Caption,Code:string);
  begin Tool(Caption,Code); Properties:=True; end;
  procedure ClipboardItem(const Caption:string; Key:Word);
  begin Add(Caption,@ClipboardClick,Key); Item.ShortCut:=ShortCut(Key,[ssCtrl]); end;
  procedure TableGroup(const Caption:string; Operation:Integer);
  begin
    Add(Caption,nil); MenuParent:=Item;
    Tool('Insert before','@table:'+IntToStr(Operation)); Tool('Insert after','@table:'+IntToStr(Operation+1));
    Tool('Delete','@table:'+IntToStr(Operation+2)); MenuParent:=EditPopup.Items;
  end;
begin
  EditPopup.Items.Clear; MenuParent:=EditPopup.Items; Visual:=CurrentVisualEditor;
  Editing:=BodyEditing or FPreambleEditing or ((ActiveBlock>=0) and Editor.Visible);
  Selected:=False; Generated:=False;
  if Editor.Visible then Selected:=Editor.SelAvail
  else if Editing then begin Selected:=Length(Visual.SelectedRects)>0; Generated:=GeneratedBlock(Visual.Formula) and not Visual.CodeOnly; end;
  if FPagedView<>nil then begin FPagedView.GetSourceSelection(A,B); Selected:=Selected or (A<>B); end
  else if (FSelectionStartBlock>=0) and (FSelectionStartBlock<>FSelectionEndBlock) then Selected:=True;
  if Selected then begin
    if Editing and not Generated then ClipboardItem('Cut',VK_X);
    ClipboardItem('Copy',VK_C);
  end;
  if not Generated then begin ClipboardItem('Paste',VK_V); Item.Enabled:=Editing and HasClipboardText; end;
  ClipboardItem('Select all',VK_A); Item.Enabled:=Editing;
  if Editor.Visible then begin
    Separator; Add('Wrap source lines',@SourceWrapClick); SetMenuChecked(Item,Editor=WrappedEditor);
    if not PluginSourceActive then begin Tool('Comment / uncomment','@comment'); Add('Visual editing',@EquationModeClick); end;
    if LinkedTeXInputAt(Editor.Text,FileName,EditorCaretOffset(Editor))<>'' then
      Add('Open file',@OpenSubfileClick);
    Exit;
  end;
  if not Editing then Exit;
  Separator;
  if (FPagedView<>nil) and Visual.CodeOnly then begin
    Tool('Comment / uncomment','@comment'); Add('Visual editing',@EquationModeClick); Exit;
  end;
  if Generated then begin
    if Pos('\maketitle',Visual.Formula)>0 then Source:='Document title settings…'
    else if (Pos('\bibliography',Visual.Formula)>0) or (Pos('\printbibliography',Visual.Formula)>0) or
      (Pos('\begin{thebibliography}',Visual.Formula)>0) then Source:='Bibliography settings…'
    else Source:='Contents settings…';
    Add(Source,@ContextEditClick,3); Add('Edit paragraph source',@SourceModeClick); Exit;
  end;
  if Visual.EditingDefinition then begin
    Add('Definition and arguments…',@DefinitionAction,3);
    Add('Add required argument',@DefinitionAction,0); Add('Add optional argument',@DefinitionAction,1);
    Add('Edit definition source',@DefinitionAction,4); SetMenuChecked(Item,Visual.DefinitionSourceEditing);
  end else if FPreambleEditing then Add('Preamble settings…',@PreambleClick)
  else begin
    Math:=Visual.EditingMath; Table:=Visual.EditingTable; Theorem:=Visual.EditingTheorem;
    Command:=Visual.CurrentCommandName; Environment:=Visual.CurrentEnvironmentName; Properties:=False;
    Source:=Visual.CurrentCommandSource;
    if ReadTeXRule(Source,Rule) then begin Add('Rule settings…',@ContextEditClick,1); Properties:=True; end
    else if ReadMathSpace(Source,SpaceWidth,Units) or ReadVerticalSpace(Source,SpaceWidth,Units) or
      (Command='indent') or (Command='noindent') then begin Add('Spacing settings…',@ContextEditClick,1); Properties:=True; end;
    if LinkedTeXInputAt(Visual.Formula,FileName,Visual.SourceCaret)<>'' then begin
      Add('Open file',@OpenSubfileClick); Add('Choose subfile…',@ContextEditClick,2); Properties:=True;
    end;
    if IsLabelReference(Command) then PropertyTool('Edit reference target…','@editref');
    if IsCitationCommand(Command) then PropertyTool('Edit bibliography citation…','@editref');
    if (Command='label') or (Command='tag') then PropertyTool('Edit label or tag…','@editref');
    if Pos('\includepdf',Visual.CurrentFigureSource)=1 then PropertyTool('Included PDF pages…','@pdfedit')
    else if Visual.CurrentFigureSource<>'' then PropertyTool('Edit figure image…','@figureedit');
    if Visual.CurrentBoxSource<>'' then PropertyTool('Box settings…','@boxoptions');
    if Visual.CurrentDiagramSource<>'' then PropertyTool('Edit diagram…','@diagramedit');
    if Visual.CurrentFloatSource<>'' then PropertyTool('Caption, label and placement…','@floatcaption');
    if Table then begin
      TableGroup('Rows',0); TableGroup('Columns',3); Tool('Merge selected cells','@table:12'); Tool('Split cell','@table:13'); PropertyTool('Table lines…','@tablelines');
      PropertyTool('Table environment options…','@environmentoptions');
    end else if Visual.CurrentEnvironmentSource('lstlisting')<>'' then
      PropertyTool('Listing options…','@environmentoptions:lstlisting');
    if Theorem then PropertyTool('Edit theorem title','@theoremtitle');
    if (Command<>'') and not Properties then Tool('Edit command and arguments…','@command');
    if Math then begin
      Tool('Inline formula','@inline'); Tool('Displayed formula','@display');
      Tool('Edit equation source','@formulasource'); SetMenuChecked(Item,Visual.FormulaSourceMode);
      if Visual.CanEditGrid(6) then begin
        Add('Rows and columns',nil); MenuParent:=Item;
        Add('Insert row below',@EquationActionClick,301); Add('Delete row',@EquationActionClick,302);
        Add('Duplicate row',@EquationActionClick,306);
        if Visual.CanEditGrid(7) then begin
          Add('Insert column',@EquationActionClick,304); Add('Delete column',@EquationActionClick,305);
          Add('Duplicate column',@EquationActionClick,307);
        end;
        MenuParent:=EditPopup.Items;
      end;
    end else begin
      if Selected and not Visual.SelectingTableCells then begin
        Separator;
        Add('Bold',@FormatClick,0); SetMenuChecked(Item,Visual.TextStyleActive('\textbf'));
        Add('Italic',@FormatClick,1); SetMenuChecked(Item,Visual.TextStyleActive('\textit'));
        Add('Underline',@FormatClick,0,TextStylePrefix+'\underline'); SetMenuChecked(Item,Visual.TextStyleActive('\underline'));
        Tool('Text color…','@textcolor'); Tool('Clear formatting','@clearformat');
      end;
      if (Copy(Visual.CurrentParagraphStyle,1,9)='@heading:') and (Visual.CurrentParagraphStyle<>'@heading:') then
        Add('Normal paragraph',@FormatClick,8);
      if not Table and not Properties then Tool('Comment / uncomment','@comment');
    end;
    Separator;
    if Selected then Add('Edit selection source in place',@SelectionSourceClick)
    else if (Command<>'') or (Environment<>'') then Add('Edit source in place',@SelectionSourceClick);
    Add('Edit paragraph source',@SourceModeClick);
  end;
end;

procedure TMainForm.OpenBibliography(Sender:TObject);
begin FBibliographyCommand.Click; end;
