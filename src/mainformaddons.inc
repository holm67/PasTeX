{ SPDX-License-Identifier: GPL-3.0-or-later }
function FindPluginAction(Items:TJSONArray; const ID:string):TJSONObject;
var I:Integer;
begin
  Result:=nil;
  for I:=0 to Items.Count-1 do begin
    if Items.Objects[I].Get('id','')=ID then Exit(Items.Objects[I]);
    if Items.Objects[I].Find('items') is TJSONArray then begin
      Result:=FindPluginAction(Items.Objects[I].Arrays['items'],ID); if Result<>nil then Exit;
    end;
  end;
end;
procedure TMainForm.RefreshAddonsRibbon;
var Catalog:TEditorAddons; Addon:TEditorAddon; I,J,K,X,Slot,CellWidth,Count:Integer; Group:TPanel;
    Actions:TJSONArray; Entry:TJSONObject; Toggle:TPluginToggle; B:TPluginActionButton; Item:TMenuItem; LabelText:TLabel;
  function Button(const Title,Caption,ID,Icon:string; Available:Boolean=True):TPluginActionButton;
  begin
    Result:=TPluginActionButton.Create(Group); Result.Parent:=Group;
    Result.SetBounds(2+(Slot div 2)*CellWidth,(Slot mod 2)*26,CellWidth-4,26); Inc(Slot);
    Result.Flat:=True; Result.ShowHint:=True; Result.Margin:=4; Result.Spacing:=5;
    Result.Caption:=Caption; Result.IconName:=Icon;
    Result.Hint:=Title; Result.HelpKeyword:=ID; Result.ToolAvailable:=Available; Result.Enabled:=Available; Result.OnClick:=@AddonActionClick;
  end;
  procedure BeginGroup(const Title:string; Count:Integer);
  begin
    Slot:=0; Group:=TViewportPanel.Create(FAddonsRow); Group.Parent:=FAddonsRow; Group.BevelOuter:=bvNone;
    Group.SetBounds(X,0,((Count+1) div 2)*CellWidth+4,66); Inc(X,Group.Width+8);
    LabelText:=TLabel.Create(Group); LabelText.Parent:=Group; LabelText.Caption:=Title;
    LabelText.AutoSize:=False; LabelText.Alignment:=taCenter; LabelText.Font.Size:=9;
    LabelText.SetBounds(0,52,Group.Width,14);
    with TBevel.Create(Group) do begin Parent:=Group; Shape:=bsRightLine; SetBounds(Group.Width-2,3,2,60); end;
  end;
  procedure CreateRow;
  begin
    FAddonsRow:=TRibbonRow.Create(FAddonsTab,'Addons');
    X:=2; CellWidth:=110; BeginGroup('Add-ons',1); Button('Manage add-ons','Manage','configure','configure');
    Canvas.Font.Assign(FAddonsRow.Font);
  end;
begin
  Catalog:=TEditorAddons.Create(True);
  try
    Catalog.Load;
    if FAddonsTab=nil then begin FAddonsTab:=TTabSheet.Create(Self); FAddonsTab.Name:='AddonsTab'; FAddonsTab.PageControl:=Ribbon; FAddonsTab.Caption:='Add-ons'; end;
    if FAddonsRow<>nil then FAddonsRow.OnResize:=nil;
    FAddonsRow:=nil;
    while FAddonsTab.ControlCount>0 do FAddonsTab.Controls[0].Free;
    for I:=0 to Catalog.Count-1 do begin
      Addon:=TEditorAddon(Catalog[I]); if not Addon.Installed or not Addon.Enabled then Continue;
      if FAddonsRow=nil then CreateRow;
      Count:=0;
      if Addon.Manifest.Find('actions') is TJSONArray then begin
        Actions:=Addon.Manifest.Arrays['actions']; Count:=Actions.Count;
      end;
      CellWidth:=110;
      for J:=0 to Count-1 do begin
        Entry:=Actions.Objects[J];
        CellWidth:=Max(CellWidth,Canvas.TextWidth(Entry.Get('shortTitle',Entry.Get('title',Addon.Name)))+52);
      end;
      BeginGroup(Addon.Name,Count+1);
      for J:=0 to Count-1 do begin
        Entry:=Actions.Objects[J];
        if Entry.Get('kind','')='checkbox' then begin
          Toggle:=TPluginToggle.Create(Group); Toggle.Parent:=Group;
          Toggle.SetBounds(6+(Slot div 2)*CellWidth,(Slot mod 2)*26,CellWidth-10,26); Inc(Slot);
          Toggle.Caption:=Entry.Get('shortTitle',Entry.Get('title','')); Toggle.Hint:=Entry.Get('description',Toggle.Caption); Toggle.ShowHint:=True;
          Toggle.HelpKeyword:=Addon.ID+':'+Entry.Get('id',''); Toggle.StatePackage:=Entry.Get('statePackage','');
          Toggle.OnClick:=@AddonActionClick;
        end else begin
          B:=Button(Entry.Get('title',Addon.Name),Entry.Get('shortTitle',Entry.Get('title',Addon.Name)),
            Addon.ID+':'+Entry.Get('id','run'),Entry.Get('icon','extension'),
            (Addon.Executable='') or (Addon.Executable='http:get') or (FindTool(Addon.Executable)<>'') or (Entry.Find('items') is TJSONArray));
          B.RequiredPackage:=Entry.Get('requiresPackage','');
          if Entry.Find('items') is TJSONArray then begin
            B.Caption:=B.Caption+' ▾';
            B.PopupMenu:=TPopupMenu.Create(B); B.PopupMenu.AutoPopup:=False; B.OnClick:=@RibbonDropDown;
            for K:=0 to Actions.Objects[J].Arrays['items'].Count-1 do begin
              Item:=TMenuItem.Create(B.PopupMenu); Item.Caption:=Actions.Objects[J].Arrays['items'].Objects[K].Get('title','');
              Item.Hint:=Addon.ID+':'+Actions.Objects[J].Arrays['items'].Objects[K].Get('id',''); Item.OnClick:=@AddonActionClick; B.PopupMenu.Items.Add(Item);
            end;
          end;
        end;
      end;
      Button('Configure '+Addon.Name,'Settings','configure:'+Addon.ID,'configure');
    end;
    if (FAddonsRow=nil) and (Ribbon.ActivePage=FAddonsTab) then SelectTabPage(HomeTab);
    SetPageVisible(FAddonsTab,FAddonsRow<>nil);
    if FAddonsRow<>nil then begin
      TRibbonRow(FAddonsRow).Finish(Group);
      ApplyTheme(FAddonsTab); RefreshRibbonIcons(FAddonsTab);
    end;
    RefreshTabTheme(Ribbon);
  finally Catalog.Free; end;
  RefreshDocumentFormatMenus;
  RefreshAddonChecks;
end;
procedure TMainForm.RefreshAddonChecks;
var Model:TPreambleModel;
  procedure Refresh(Parent:TWinControl);
  var J:Integer; Control:TControl; Handler:TNotifyEvent;
  begin
    for J:=0 to Parent.ControlCount-1 do begin
      Control:=Parent.Controls[J];
      if Control is TPluginActionButton then begin
        with TPluginActionButton(Control) do Enabled:=ToolAvailable and
          ((RequiredPackage='') or (Model.PackageIndex(RequiredPackage)>=0));
      end else if Control is TPluginToggle then begin
        Handler:=TPluginToggle(Control).OnClick; TPluginToggle(Control).OnClick:=nil;
        try TPluginToggle(Control).Checked:=Model.PackageIndex(TPluginToggle(Control).StatePackage)>=0;
        finally TPluginToggle(Control).OnClick:=Handler; end;
      end else if Control is TWinControl then Refresh(TWinControl(Control));
    end;
  end;
begin
  if FAddonsRow=nil then Exit; Model:=TPreambleModel.Create;
  try
    Model.Load(Document.Preamble);
    Refresh(FAddonsTab);
  finally Model.Free; end;
end;
procedure TMainForm.AddonActionClick(Sender:TObject);
var ID,ActionID,Scope,Source,Selection,Code,Language,Value,Format,Placement,Root:string;
    Catalog:TEditorAddons; Addon:TEditorAddon; Context,Response:TJSONObject; Command:TJSONObject; Ini:TIniFile;
    A,B,P,Offset,First,Finish,InsertAt,CaretOffset,SelectionLength:Integer; Visual:TMathEditor; Target,Span:TMathSpan; Listing,DocumentContext:Boolean; Preamble:TPreambleModel; Session:TOpenDocument;
begin
  if ToolJobBusy then Exit;
  FinishInput;
  if Sender is TMenuItem then ID:=TMenuItem(Sender).Hint else ID:=TControl(Sender).HelpKeyword;
  if (ID='configure') or (Copy(ID,1,10)='configure:') then begin AddonsClick(Sender); Exit; end;
  if (Sender is TPluginToggle) and (TPluginToggle(Sender).StatePackage<>'') then begin
    Preamble:=TPreambleModel.Create;
    try Preamble.Load(Document.Preamble);
      if (Preamble.PackageIndex(TPluginToggle(Sender).StatePackage)>=0)=TPluginToggle(Sender).Checked then Exit;
    finally Preamble.Free; end;
  end;
  P:=Pos(':',ID); ActionID:=Copy(ID,P+1,MaxInt); ID:=Copy(ID,1,P-1); Catalog:=TEditorAddons.Create(True); Context:=nil; Response:=nil;
  try
  try
    Catalog.Load; Addon:=Catalog.Find(ID); if Addon=nil then raise Exception.Create('The plug-in is no longer installed');
    Scope:='none'; DocumentContext:=False; Command:=FindPluginAction(Addon.Manifest.Arrays['actions'],ActionID);
    if Command<>nil then begin
      Scope:=Command.Get('scope','none'); DocumentContext:=Command.Get('contextSource','')='document';
      if Command.Get('requiresSavedDocument',False) and ((FileName='') or Modified) then
        if not SaveDocument(False) then Exit;
    end;
    if (Scope='body') and (EditingMath or FPreambleEditing or Document.PreambleOnly) then begin StatusText:='Place the caret in body text to insert this environment.'; Exit; end;
    Session:=TOpenDocument(FSessions[FSessionIndex]); Visual:=CurrentVisualEditor;
    if Editor.Visible then begin Source:=Editor.Text; Offset:=EditorCaretOffset(Editor); Selection:=Editor.SelText; end
    else begin Source:=Visual.Formula; Offset:=Visual.SourceCaret; Visual.GetSourceSelection(A,B); Selection:=Copy(Source,Min(A,B)+1,Abs(A-B)); end;
    Context:=TJSONObject.Create(['document',FileName,'directory',DocumentDirectory,'selection',Selection,'source',Source,'caret',Offset]);
    if DocumentContext then begin
      Context.Strings['source']:=NativeDocumentSource; Root:=Session.RootName; if Root='' then Root:=FileName;
      Context.Add('rootDocument',Root);
      if Root<>'' then Context.Strings['directory']:=ExtractFileDir(Root);
    end;
    Listing:=ListingAt(Source,Offset,First,Finish,Code,Language); Context.Add('listing',Listing);
    if Listing then Context.Add('code',Code) else Context.Add('code',Selection); Context.Add('language',Language);
    Target:=Default(TMathSpan);
    for Span in FindMath(Source) do if (Offset>=Span.Start-1) and (Offset<=Span.Start+Span.Count-1) then begin Target:=Span; Break; end;
    if Sender is TCheckBox then Context.Add('checked',TCheckBox(Sender).Checked);
    if Target.Start>0 then begin
      Context.Add('math',Copy(Source,Target.Start,Target.Count)); Context.Add('mathCaret',Offset-Target.Start+1);
      Context.Add('mathEnvironment',Target.Environment);
    end;
    if (Scope='math') and (Target.Start=0) then begin StatusText:='Place the caret in the formula to calculate.'; Exit; end;
    Response:=RunPluginAction(Self,Addon,ActionID,Context); if Response=nil then Exit;
    if Response.Get('openFile','')<>'' then begin LoadDocument(Response.Get('openFile','')); Exit; end;
    if Response.Get('openURL','')<>'' then begin
      Value:=Response.Get('openURL','');
      if (Pos('https://',Value)=1) or (Pos('http://',Value)=1) then OpenURL(Value);
      Exit;
    end;
    if Response.Get('reload',False) and (Session=TOpenDocument(FSessions[FSessionIndex])) and not Modified then LoadDocument(FileName,True);
    if Response.Get('output','')<>'' then ShowText(Addon.Name,Response.Get('output',''));
    if Response.Get('text','')<>'' then begin
      if Editor.Visible then Value:=Editor.Text else Value:=CurrentVisualEditor.Formula;
      if (FSessions.IndexOf(Session)<>FSessionIndex) or (Value<>Source) then begin
        ShowText('Plug-in result — document changed',Response.Get('text','')); Exit;
      end;
      Visual:=CurrentVisualEditor;
    end;
    if Response.Get('texInputs','')<>'' then begin
      Ini:=EditSettings;
      try Ini.WriteString('Plugin.'+ID,'CompileTexInputs',Response.Get('texInputs','')); Ini.UpdateFile; finally Ini.Free; end;
      StatusText:='Package search path configured: '+Response.Get('texInputs',''); QueuePreview; Exit;
    end;
    if Response.Get('compileEnabled',False) or (Response.Find('packages') is TJSONArray) or (Response.Find('removePackages') is TJSONArray) then begin
      if Response.Get('compileEnabled',False) then begin
        Ini:=EditSettings;
        try Ini.WriteBool('Compiler','ExtensionSteps',True); Ini.WriteBool('Plugin.'+ID,'CompileEnabled',True); Ini.UpdateFile; finally Ini.Free; end;
      end;
      if (Response.Find('packages') is TJSONArray) or (Response.Find('removePackages') is TJSONArray) then begin
        Preamble:=TPreambleModel.Create;
        try
          Preamble.Load(Document.Preamble);
          if Response.Find('packages') is TJSONArray then
            for P:=0 to Response.Arrays['packages'].Count-1 do if Preamble.PackageIndex(Response.Arrays['packages'].Strings[P])<0 then Preamble.SetPackage(Response.Arrays['packages'].Strings[P],'');
          if Response.Find('removePackages') is TJSONArray then
            for P:=0 to Response.Arrays['removePackages'].Count-1 do begin
              A:=Preamble.PackageIndex(Response.Arrays['removePackages'].Strings[P]); if A>=0 then Preamble.Packages.Delete(A);
            end;
          if Preamble.Source<>Document.Preamble then begin RecordVisualEdit; Document.Preamble:=Preamble.Source; Modified:=True; UpdateTitle; RefreshProjectContext; RefreshPreambleEditor; end;
        finally Preamble.Free; end;
      end;
      RefreshAddonChecks; QueuePreview; if FPagedView=nil then Due:=0; Exit;
    end;
    Value:=Response.Get('text',''); if Value='' then Exit; Format:=Response.Get('format','plain'); Placement:=Response.Get('placement','selection');
    if Placement='source-range' then begin
      A:=EnsureRange(Response.Get('offset',0),0,Length(Source)); B:=EnsureRange(A+Response.Get('count',0),A,Length(Source));
      CaretOffset:=EnsureRange(Response.Get('caretOffset',Length(Value)),0,Length(Value));
      if Editor.Visible then ReplaceEditorText(Editor,Source,ReplaceSourceRange(Source,A,B,Value),A+CaretOffset,A+CaretOffset)
      else Visual.ReplaceSource(ReplaceSourceRange(Source,A,B,Value),A+CaretOffset);
    end else if ((Placement='math-end') or (Placement='math-offset')) and (Target.Start>0) then begin
      if Placement='math-offset' then InsertAt:=Target.Start-1+EnsureRange(Response.Get('offset',Target.Count),0,Target.Count)
      else begin
        if Copy(TrimRight(Context.Get('math','')),Length(TrimRight(Context.Get('math',''))),1)<>'=' then Value:='='+Value;
        InsertAt:=Target.Start+Target.Count-1;
      end;
      if Editor.Visible then begin SetEditorSelection(Editor,Source,InsertAt,InsertAt); Editor.SelText:=Value; end
      else begin Visual.SetSourceCaret(InsertAt); Visual.InsertTeX(Value); end;
    end else if Listing and (Placement='after-listing') then begin
      Value:=LineEnding+'\begin{verbatim}'+LineEnding+Value+LineEnding+'\end{verbatim}'+LineEnding;
      if Editor.Visible then begin SetEditorSelection(Editor,Source,Finish,Finish); Editor.SelText:=Value; end
      else begin Visual.SetSourceCaret(Finish); Visual.InsertBody(Value,Length(Value)); end;
    end else begin
      if (Format='plain') and not PluginSourceActive then Value:=EscapeTeXText(Value);
      CaretOffset:=EnsureRange(Response.Get('caretOffset',Length(Value)),0,Length(Value));
      SelectionLength:=EnsureRange(Response.Get('selectionLength',0),0,Length(Value)-CaretOffset);
      if (Format='math') and not EditingMath then begin Value:='$'+Value+'$'; Inc(CaretOffset); end;
      if Response.Find('caretOffset')<>nil then begin
        if Editor.Visible then begin
          EditorSelectionRange(Editor,A,B);
          ReplaceEditorText(Editor,Source,ReplaceSourceRange(Source,A,B,Value),A+CaretOffset,A+CaretOffset+SelectionLength);
        end else begin
          Visual.InsertBody(Value,CaretOffset); A:=Visual.SourceCaret; if SelectionLength>0 then Visual.SetSourceSelection(A,A+SelectionLength);
        end;
      end else InsertBodySource(Value);
    end;
  except on E:Exception do MessageDlg(E.Message,mtError,[mbOK],0); end;
  finally Response.Free; Context.Free; Catalog.Free; end;
end;
