unit SettingsForm;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses Classes, IniFiles, Forms, Controls, StdCtrls, Spin, ComCtrls, ExtCtrls, Dialogs, SynEdit, SourceStyle;
type
  TSettingsForm=class(TForm)
    Pages:TPageControl;
    AppearanceTab,SourceTab,PreviewTab,CompilerTab:TTabSheet;
    CompilerExecutable:TEdit;
    RestoreButton:TButton;
    CompilerArgs:TMemo;
    ExtensionSteps:TCheckBox;
    Footer:TPanel;
    AppearanceLabel,FontLabel,EngineLabel,SourceFontLabel,ScaleLabel,DiagramRendererLabel:TLabel;
    Appearance,DefaultEngine,SourceFont,PreviewScale,DiagramRenderer:TComboBox;
    SourceWrap,DiagramBackend,HighlightEnabled,RealtimeCompile:TCheckBox;
    HighlightScheme,HighlightToken:TComboBox;
    HighlightColor:TColorButton;
    SourcePreview:TSynEdit;
    SourceSize:TSpinEdit;
    ApplyButton,CancelButton:TButton;
    procedure ApplyClick(Sender:TObject);
    procedure LiveChange(Sender:TObject);
    procedure TokenChanged(Sender:TObject);
    procedure ColorChanged(Sender:TObject);
    procedure CompilerChanged(Sender:TObject);
  private
    FProfiles:array of record
      Executable,Arguments,SavedExecutable,SavedArguments:string;
    end;
    FEngineIndex:Integer;
    FUpdating,FCustomDark,FApplying:Boolean;
    FColors:TSourcePalette;
    procedure KeepCommand;
    function HasChanges(I:Integer):Boolean;
    procedure RefreshPreview;
  public
    OnApply:TNotifyEvent;
    function WriteCommands(Ini:TIniFile):Boolean;
    function CloseQuery:Boolean; override;
    constructor Create(AOwner:TComponent); override;
    destructor Destroy; override;
    function Highlighting:TSourceHighlight;
    procedure SelectEngine(const Engine:string);
  end;
implementation
uses Math, SourceFonts, DiagramPreview, UITheme, ToolJobs, SysUtils;
{$R *.lfm}
constructor TSettingsForm.Create(AOwner:TComponent);
var Token:TSourceToken;
begin
  FUpdating:=True; FEngineIndex:=-1;
  inherited Create(AOwner);
  try
    SourceFontNames(SourceFont.Items); SourceFont.Style:=csDropDownList;
    SourceFont.ItemIndex:=SourceFont.Items.IndexOf(DefaultSourceFont);
    DiagramBackend.Checked:=DiagramPreviewEnabled; DiagramRenderer.ItemIndex:=Ord(SelectedDiagramBackend);
    HighlightEnabled.Checked:=SourceHighlight.Enabled; HighlightScheme.ItemIndex:=Ord(SourceHighlight.Scheme);
    FColors:=SourceHighlight.Colors; FCustomDark:=SourceHighlight.CustomDark;
    for Token:=Low(TSourceToken) to High(TSourceToken) do HighlightToken.Items.Add(SourceTokenNames[Token]);
    HighlightToken.ItemIndex:=Ord(stCommand); UseNativeSourceFonts(SourcePreview);
    SourcePreview.Text:='% Example source'+LineEnding+'\section{Example}'+LineEnding+
      'Text with \textbf{bold} and $\frac{x^2}{2}$.'+LineEnding+'\begin{equation} E=mc^2 \end{equation}';
    ExtensionSteps.Checked:=ExtensionBuildEnabled;
    SetLength(FProfiles,DefaultEngine.Items.Count);
    CompilerChanged(DefaultEngine);
  finally FUpdating:=False; end;
  RefreshPreview;
end;
destructor TSettingsForm.Destroy;
begin
  FUpdating:=True; OnApply:=nil; CancelTabUpdates(Pages); inherited Destroy;
end;
function TSettingsForm.Highlighting:TSourceHighlight;
begin
  Result.CustomDark:=FCustomDark; Result.Enabled:=HighlightEnabled.Checked; Result.Scheme:=TSourceScheme(EnsureRange(HighlightScheme.ItemIndex,0,3)); Result.Colors:=FColors;
end;
procedure TSettingsForm.RefreshPreview;
var Palette:TSourcePalette; WasUpdating:Boolean;
begin
  if SourcePreview=nil then Exit; WasUpdating:=FUpdating; FUpdating:=True;
  try
    DiagramRenderer.Enabled:=DiagramBackend.Checked; HighlightScheme.Enabled:=HighlightEnabled.Checked;
    HighlightToken.Enabled:=HighlightEnabled.Checked; HighlightColor.Enabled:=HighlightEnabled.Checked;
    Palette:=SourcePalette(Highlighting); HighlightColor.ButtonColor:=Palette[TSourceToken(EnsureRange(HighlightToken.ItemIndex,0,5))];
    SourcePreview.Font.Name:=NormalizeSourceFont(SourceFont.Text); SourcePreview.Font.Size:=SourceSize.Value;
    ApplySourceStyle(SourcePreview,Highlighting);
  finally FUpdating:=WasUpdating; end;
end;
procedure TSettingsForm.ApplyClick(Sender:TObject);
var I:Integer;
begin
  if not Assigned(OnApply) then Exit;
  KeepCommand;
  FApplying:=True;
  try OnApply(Self); finally FApplying:=False; end;
  for I:=0 to High(FProfiles) do with FProfiles[I] do begin
    SavedExecutable:=Executable; SavedArguments:=Arguments;
  end;
  RefreshPreview;
end;
procedure TSettingsForm.KeepCommand;
begin
  if FEngineIndex<0 then Exit;
  with FProfiles[FEngineIndex] do begin
    Executable:=Trim(CompilerExecutable.Text);
    if Executable='' then Executable:=DefaultEngine.Items[FEngineIndex];
    Arguments:=TrimRight(AdjustLineBreaks(CompilerArgs.Text,tlbsLF));
  end;
end;
function TSettingsForm.HasChanges(I:Integer):Boolean;
begin
  with FProfiles[I] do Result:=(Executable<>SavedExecutable) or (Arguments<>SavedArguments);
end;
function TSettingsForm.CloseQuery:Boolean;
var I:Integer;
begin
  Result:=inherited CloseQuery;
  if not Result then Exit;
  KeepCommand;
  for I:=0 to High(FProfiles) do if HasChanges(I) then begin
    case MessageDlg('Save changes to the TeX commands?',mtConfirmation,[mbYes,mbNo,mbCancel],0) of
      mrYes:ApplyClick(ApplyButton);
      mrNo:Exit;
      else Result:=False;
    end;
    Exit;
  end;
end;
function TSettingsForm.WriteCommands(Ini:TIniFile):Boolean;
var I,J:Integer; Section:string; Lines:TStringList;
begin
  Result:=False;
  if not FApplying then Exit;
  Lines:=TStringList.Create;
  try
    for I:=0 to High(FProfiles) do if HasChanges(I) then with FProfiles[I] do begin
      Section:='Compiler.'+DefaultEngine.Items[I];
      Lines.Text:=Arguments;
      Ini.EraseSection(Section);
      Ini.WriteString(Section,'Executable',Executable);
      Ini.WriteInteger(Section,'ArgumentCount',Lines.Count);
      for J:=0 to Lines.Count-1 do Ini.WriteString(Section,'Argument'+IntToStr(J),Lines[J]);
      if I=FEngineIndex then Result:=True;
    end;
  finally Lines.Free; end;
end;
procedure TSettingsForm.SelectEngine(const Engine:string);
var I:Integer;
begin
  I:=DefaultEngine.Items.IndexOf(Engine);
  if I<0 then Exit;
  DefaultEngine.ItemIndex:=I;
  CompilerChanged(DefaultEngine);
end;
procedure TSettingsForm.CompilerChanged(Sender:TObject);
var I:Integer;
begin
  I:=DefaultEngine.ItemIndex;
  if (I<0) or (I>High(FProfiles)) then Exit;
  if Sender=RestoreButton then begin
    CompilerExecutable.Text:=DefaultEngine.Items[I]; CompilerArgs.Text:=DefaultCompilerArguments;
    Exit;
  end;
  if I=FEngineIndex then Exit;
  KeepCommand;
  FEngineIndex:=I;
  with FProfiles[I] do begin
    if Executable='' then begin
      CompilerProfile(DefaultEngine.Items[I],Executable,Arguments);
      Arguments:=TrimRight(Arguments); SavedExecutable:=Executable; SavedArguments:=Arguments;
    end;
    CompilerExecutable.TextHint:=DefaultEngine.Items[I];
    CompilerExecutable.Text:=Executable; CompilerArgs.Text:=Arguments;
  end;
  LiveChange(Sender);
end;
procedure TSettingsForm.LiveChange(Sender:TObject);
begin
  if FUpdating or (csLoading in ComponentState) then Exit;
  if Assigned(OnApply) then OnApply(Self); RefreshPreview;
end;
procedure TSettingsForm.TokenChanged(Sender:TObject);
begin if not FUpdating then RefreshPreview; end;
procedure TSettingsForm.ColorChanged(Sender:TObject);
var Palette:TSourcePalette;
begin
  if FUpdating then Exit; Palette:=SourcePalette(Highlighting);
  if HighlightScheme.ItemIndex<>Ord(ssCustom) then FCustomDark:=(HighlightScheme.ItemIndex=Ord(ssDark)) or
    ((HighlightScheme.ItemIndex=Ord(ssAppearance)) and DarkMode);
  Palette[TSourceToken(EnsureRange(HighlightToken.ItemIndex,0,5))]:=HighlightColor.ButtonColor; FColors:=Palette;
  FUpdating:=True; try HighlightScheme.ItemIndex:=Ord(ssCustom); finally FUpdating:=False; end;
  LiveChange(Sender);
end;
end.
