unit SourceStyle;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses Classes, Graphics, IniFiles, SynEdit, SynEditWrappedView;
type
  {$IF DECLARED(TLazSynWordWrapView)}
  TWrappedSource=TLazSynEditLineWrapPlugin;
  {$ELSE}
  TWrappedSource=class(TLazSynEditLineWrapPlugin)
  private
    FFirst,FLast:TPoint;
    FRowCount,FColumnCount,FWrappedRows:Integer;
    procedure Rewrap(Sender:TObject);
    procedure RepaintBrackets(FirstLine,LastLine:Integer);
  public
    constructor Create(AOwner:TComponent); override;
    destructor Destroy; override;
  end;
  {$ENDIF}
  TSourceScheme=(ssAppearance,ssLight,ssDark,ssCustom);
  TSourceToken=(stText,stCommand,stComment,stMath,stBrace,stBracket);
  TSourcePalette=array[TSourceToken] of TColor;
  TSourceHighlight=record Enabled,CustomDark:Boolean; Scheme:TSourceScheme; Colors:TSourcePalette; end;
const SourceTokenNames:array[TSourceToken] of string=('Text','Commands','Comments','Math delimiters','Braces','Brackets');
var SourceHighlight:TSourceHighlight;
function SourcePalette(const Settings:TSourceHighlight):TSourcePalette;
function SourceBackgroundColor:TColor;
function SourceForegroundColor:TColor;
function SourceCommentStart(const Code:string; First:Integer):Integer;
procedure PaintSourceLine(Canvas:TCanvas; X,Y:Integer; const Code:string; const Stops:array of Integer; InComment:Boolean);
procedure ApplySourceStyle(Editor:TSynEdit); overload;
function SourceEditorText(Editor:TSynEdit):string;
procedure ApplySourceStyle(Editor:TSynEdit; const Settings:TSourceHighlight); overload;
procedure ReadSourceHighlight(Ini:TCustomIniFile);
procedure WriteSourceHighlight(Ini:TCustomIniFile);
implementation
uses SysUtils, Math, Types, LazUTF8, LCLIntf, SynEditTypes, UITheme, SourceFonts,
  {$IF NOT DECLARED(TLazSynWordWrapView)}SynEditMarkupBracket, LazSynEditText,{$ENDIF}
  SynHighlighterTeX, {$IFNDEF LCLgtk3}EditorClipboard,{$ENDIF} SourceCompletion, TeXTextMetrics;
type TSourceCanvas=class(TCanvas);
var CodeHighlighter:TSynTeXSyn;
{$IF NOT DECLARED(TLazSynWordWrapView)}
{ Earlier SynEdit versions need explicit invalidation for changes within a wrapped line. }
type TBracketAccess=class(TSynEditMarkupBracket);
  {$IF DEFINED(LCLqt5) or DEFINED(LCLqt6)}
  TSourceDisplay=class(TLazSynDisplayWordWrap)
  private
    FLine,FRow:string;
    FAscii:Boolean;
    FOffset:Integer;
  public
    procedure SetHighlighterTokensLine(Row:TLineIdx; out Line:TLineIdx;
      out First,Count:Integer); override;
    function GetNextHighlighterToken(out Token:TLazSynDisplayTokenInfo):Boolean; override;
  end;
  {$ENDIF}
{$IF DEFINED(LCLqt5) or DEFINED(LCLqt6)}
procedure TSourceDisplay.SetHighlighterTokensLine(Row:TLineIdx; out Line:TLineIdx; out First,Count:Integer);
var S:string;
begin
  inherited SetHighlighterTokensLine(Row,Line,First,Count);
  FOffset:=0; FRow:='';
  if (Count<=0) or (Line<0) or (Line>=FLineMappingView.NextLines.Count) then begin FLine:=''; Exit; end;
  S:=FLineMappingView.NextLines.Strings[Line];
  { Qt converts each glyph from a zero-terminated string. Bound that scan to
    the display row and leave Unicode runs intact for bidirectional shaping. }
  if Pointer(S)<>Pointer(FLine) then begin
    FLine:=S;
    FAscii:=(Length(S)>512) and (UTF8Length(S)=Length(S));
  end;
  if FAscii then FRow:=Copy(S,First,Count);
end;
function TSourceDisplay.GetNextHighlighterToken(out Token:TLazSynDisplayTokenInfo):Boolean;
begin
  Result:=inherited GetNextHighlighterToken(Token);
  if not Result or (FRow='') or (Token.TokenLength<=0) then Exit;
  if (Token.TokenStart=nil) or (Token.TokenLength>Length(FRow)-FOffset) or
     not CompareMem(Token.TokenStart,@FRow[FOffset+1],Token.TokenLength) then begin
    FOffset:=Length(FRow); Exit;
  end;
  Token.TokenStart:=@FRow[FOffset+1]; Inc(FOffset,Token.TokenLength);
end;
{$ENDIF}
constructor TWrappedSource.Create(AOwner:TComponent);
begin
  inherited Create(AOwner);
  {$IF DEFINED(LCLqt5) or DEFINED(LCLqt6)}
  FLineMapView.SetDisplayView(TSourceDisplay.Create(FLineMapView,Self));
  {$ENDIF}
  FLineMapView.AddLinesChangedHandler(@Rewrap);
  if Editor.MarkupByClass[TSynEditMarkupBracket]<>nil then
    Editor.MarkupByClass[TSynEditMarkupBracket].InvalidateLinesMethod:=@RepaintBrackets;
end;
destructor TWrappedSource.Destroy;
begin
  if Assigned(Editor) and not (csDestroying in Editor.ComponentState) then
    FLineMapView.RemoveLinesChangedHandler(@Rewrap);
  if Assigned(Editor) and not (csDestroying in Editor.ComponentState) and
     (Editor.MarkupByClass[TSynEditMarkupBracket]<>nil) then
    Editor.MarkupByClass[TSynEditMarkupBracket].InvalidateLinesMethod:=@Editor.InvalidateLines;
  inherited Destroy;
end;
procedure TWrappedSource.Rewrap(Sender:TObject);
var LowLine,HighLine,First,Last:TLineIdx; W,I,Rows,Extra:Integer;
begin
  if not FLineMapView.Tree.NeedsValidation then Exit;
  W:=WrapColumn; Rows:=FLineMapView.NextLines.Count;
  First:=Rows; Last:=-1;
  while FLineMapView.Tree.NextBlockForValidation(LowLine,HighLine) do begin
    First:=Min(First,LowLine); Last:=Max(Last,HighLine);
    for I:=LowLine to HighLine do
      FLineMapView.Tree.ValidateLine(I,CalculateWrapForLine(I,W));
  end;
  FLineMapView.Tree.EndValidate;
  Extra:=FLineMapView.Tree.ViewedLineCountDifference;
  { An edit that preserves the number of rows leaves every other line in place. }
  if (First=Last) and (Rows=FRowCount) and (W=FColumnCount) and (Extra=FWrappedRows) then
    Editor.InvalidateLines(First+1,First+1)
  else begin
    FRowCount:=Rows; FColumnCount:=W; FWrappedRows:=Extra;
    FLineMapView.SendNotification(senrLineMappingChanged,FLineMapView,0,0);
    Editor.Invalidate;
  end;
end;
procedure TWrappedSource.RepaintBrackets(FirstLine,LastLine:Integer);
var A,B:TPoint;
  procedure Redraw(const P:TPoint);
  var Pixel:TPoint; R:TRect;
  begin
    if (P.Y<1) or (P.Y>Editor.Lines.Count) or (P.X<1) or (P.X>Length(Editor.Lines[P.Y-1])) then Exit;
    Pixel:=Editor.RowColumnToPixels(Editor.LogicalToPhysicalPos(P));
    R:=Rect(0,Pixel.Y,Editor.ClientWidth,Pixel.Y+Editor.LineHeight);
    if (R.Bottom>0) and (R.Top<Editor.ClientHeight) then InvalidateRect(Editor.Handle,@R,False);
  end;
begin
  if (Editor=nil) or (csDestroying in Editor.ComponentState) or not Editor.HandleAllocated then Exit;
  if (FirstLine<>LastLine) or (FirstLine<1) or (FirstLine>Editor.Lines.Count) or
     (Length(Editor.Lines[FirstLine-1])<=WrapColumn) then begin
    Editor.InvalidateLines(FirstLine,LastLine); Exit;
  end;
  { SynEdit invalidates the entire logical line. A paragraph can span hundreds of rows. }
  A:=Point(0,0); B:=A;
  if eoBracketHighlight in Editor.Options then
    TBracketAccess(Editor.MarkupByClass[TSynEditMarkupBracket]).FindMatchingBracketPair(Editor.LogicalCaretXY,A,B);
  Redraw(FFirst); Redraw(FLast); Redraw(A); Redraw(B);
  FFirst:=A; FLast:=B;
end;
{$ENDIF}
function SourceBackgroundColor:TColor;
var Dark:Boolean;
begin
  Dark:=(SourceHighlight.Scheme=ssDark) or ((SourceHighlight.Scheme=ssAppearance) and DarkMode);
  if SourceHighlight.Scheme=ssCustom then Dark:=SourceHighlight.CustomDark;
  Result:=clWhite; if Dark then Result:=$242424;
end;
function SourceForegroundColor:TColor;
var Palette:TSourcePalette;
begin
  Palette:=SourcePalette(SourceHighlight); Result:=Palette[stText];
  if not SourceHighlight.Enabled then begin
    Result:=$202020; if SourceBackgroundColor<>clWhite then Result:=$EEEEEE;
  end;
end;
function SourceCommentStart(const Code:string; First:Integer):Integer;
begin
  Result:=Max(1,First);
  while (Result<=Length(Code)) and not (Code[Result] in [#10,#13]) do begin
    if Code[Result]='%' then Exit;
    if (Code[Result]='\') and (Result<Length(Code)) and not (Code[Result+1] in [#10,#13]) then Inc(Result);
    Inc(Result);
  end;
  Result:=0;
end;
procedure PaintSourceLine(Canvas:TCanvas; X,Y:Integer; const Code:string; const Stops:array of Integer; InComment:Boolean);
const TokenStyle:array[TtkTokenKind] of TSourceToken=(
  stBrace,stBracket,stText,stText,stText,stComment,stCommand,stMath);
var Palette:TSourcePalette; Token:PChar; Count,Left,Offset:Integer; Kind:TtkTokenKind;
begin
  if Code='' then Exit;
  Canvas.Brush.Style:=bsClear;
  if InComment or not SourceHighlight.Enabled then begin
    if SourceHighlight.Enabled then Canvas.Font.Color:=SourcePalette(SourceHighlight)[stComment]
    else Canvas.Font.Color:=SourceForegroundColor;
    Canvas.TextOut(X,Y,Code); Exit;
  end;
  Palette:=SourcePalette(SourceHighlight); Offset:=0;
  if CodeHighlighter=nil then CodeHighlighter:=TSynTeXSyn.Create(nil);
  CodeHighlighter.ResetRange;
  {$IF DECLARED(TSynControlFont)}
  CodeHighlighter.SetAlternativeLineTextForGetTokens(Code,0);
  {$ELSE}
  CodeHighlighter.SetLine(Code,0);
  {$ENDIF}
  { Layout already supplies the next token's position. TextOut measures
    it again to advance the pen, even for spaces. }
  Canvas.Changing;
  try
    while not CodeHighlighter.GetEol do begin
      CodeHighlighter.GetTokenEx(Token,Count); Kind:=CodeHighlighter.GetTokenID;
      if (Count>0) and (Kind<>tkSpace) then begin
        if Offset<Length(Stops) then Left:=X+Stops[Offset]
        else Left:=X+TeXTextWidth(Canvas,Copy(Code,1,CodeHighlighter.GetTokenPos));
        Canvas.Font.Color:=Palette[TokenStyle[Kind]];
        TSourceCanvas(Canvas).RequiredState([csHandleValid,csFontValid,csBrushValid]);
        ExtUTF8Out(Canvas.Handle,Left,Y,0,nil,Token,Count,nil);
      end;
      Inc(Offset,UTF8Length(Token,Count));
      CodeHighlighter.Next;
    end;
  finally Canvas.Changed; end;
end;
function SourcePalette(const Settings:TSourceHighlight):TSourcePalette;
var Dark:Boolean;
begin
  if Settings.Scheme=ssCustom then Exit(Settings.Colors);
  Dark:=(Settings.Scheme=ssDark) or ((Settings.Scheme=ssAppearance) and DarkMode);
  if Dark then begin
    Result[stText]:=$EEEEEE; Result[stCommand]:=$F0C58A; Result[stComment]:=$91BF87;
    Result[stMath]:=$D4A6E3; Result[stBrace]:=$83D6DF; Result[stBracket]:=$B5ADFF;
  end else begin
    Result[stText]:=$202020; Result[stCommand]:=$9F441B; Result[stComment]:=$357532;
    Result[stMath]:=$8B2789; Result[stBrace]:=$00668A; Result[stBracket]:=$A04479;
  end;
end;
procedure ApplySourceStyle(Editor:TSynEdit; const Settings:TSourceHighlight);
var Palette:TSourcePalette; I:Integer; Highlighter:TSynTeXSyn; Background,Foreground,GutterText:TColor; Dark:Boolean;
begin
  if Editor=nil then Exit;
  { Trailing whitespace can be TeX input, including a control space. }
  Editor.Options:=Editor.Options-[eoTrimTrailingSpaces];
  {$IFNDEF LCLgtk3}ConfigureClipboard(Editor);{$ENDIF}
  EnsureSourceCompletion(Editor);
  Dark:=(Settings.Scheme=ssDark) or ((Settings.Scheme=ssAppearance) and DarkMode);
  if Settings.Scheme=ssCustom then Dark:=Settings.CustomDark;
  Background:=clWhite; if Dark then Background:=$242424;
  Palette:=SourcePalette(Settings); Foreground:=$202020; if Dark then Foreground:=$EEEEEE;
  if Settings.Enabled then Foreground:=Palette[stText];
  Editor.Color:=Background; Editor.Font.Color:=Foreground; SmoothSourceFont(Editor.Font);
  Editor.LineHighlightColor.Background:=clNone;
  Editor.SelectedColor.Background:=$915F36; Editor.SelectedColor.Foreground:=clWhite;
  GutterText:=Foreground; if Dark then GutterText:=clWhite;
  StyleSourceGutter(Editor); Editor.Gutter.Color:=Background;
  Editor.Gutter.CurrentLineColor.Background:=Background; Editor.Gutter.CurrentLineColor.Foreground:=GutterText;
  for I:=0 to Editor.Gutter.Parts.Count-1 do begin
    Editor.Gutter.Parts[I].MarkupInfo.Background:=Background;
    Editor.Gutter.Parts[I].MarkupInfo.Foreground:=GutterText;
  end;
  if Editor.Highlighter=nil then Editor.Highlighter:=TSynTeXSyn.Create(Editor);
  if Editor.Highlighter is TSynTeXSyn then begin
    Highlighter:=TSynTeXSyn(Editor.Highlighter);
    for I:=0 to Highlighter.AttrCount-1 do begin
      Highlighter.Attribute[I].Background:=clNone; Highlighter.Attribute[I].Foreground:=Foreground;
      Highlighter.Attribute[I].Style:=[];
    end;
    if Settings.Enabled then begin
      Highlighter.ControlSequenceAttri.Foreground:=Palette[stCommand]; Highlighter.CommentAttri.Foreground:=Palette[stComment];
      Highlighter.MathmodeAttri.Foreground:=Palette[stMath]; Highlighter.BraceAttri.Foreground:=Palette[stBrace];
      Highlighter.BracketAttri.Foreground:=Palette[stBracket];
    end;
  end;
  Editor.Invalidate;
end;
procedure ApplySourceStyle(Editor:TSynEdit);
begin ApplySourceStyle(Editor,SourceHighlight); end;
function SourceEditorText(Editor:TSynEdit):string;
var Last:Integer;
begin
  Last:=Editor.Lines.Count-1; Result:='';
  if Last>=0 then Result:=Editor.TextBetweenPoints[Point(1,1),Point(Length(Editor.Lines[Last])+1,Last+1)];
end;
procedure ReadSourceHighlight(Ini:TCustomIniFile);
var Token:TSourceToken;
begin
  SourceHighlight.Enabled:=Ini.ReadBool('SourceHighlight','Enabled',True);
  SourceHighlight.CustomDark:=Ini.ReadBool('SourceHighlight','CustomDark',False);
  SourceHighlight.Scheme:=TSourceScheme(EnsureRange(Ini.ReadInteger('SourceHighlight','Scheme',0),0,3));
  for Token:=Low(TSourceToken) to High(TSourceToken) do SourceHighlight.Colors[Token]:=Ini.ReadInteger('SourceHighlight',SourceTokenNames[Token],SourceHighlight.Colors[Token]);
end;
procedure WriteSourceHighlight(Ini:TCustomIniFile);
var Token:TSourceToken;
begin
  Ini.WriteBool('SourceHighlight','CustomDark',SourceHighlight.CustomDark);
  Ini.WriteBool('SourceHighlight','Enabled',SourceHighlight.Enabled); Ini.WriteInteger('SourceHighlight','Scheme',Ord(SourceHighlight.Scheme));
  for Token:=Low(TSourceToken) to High(TSourceToken) do Ini.WriteInteger('SourceHighlight',SourceTokenNames[Token],SourceHighlight.Colors[Token]);
end;
initialization
  SourceHighlight.Enabled:=True; SourceHighlight.Scheme:=ssAppearance; SourceHighlight.Colors:=SourcePalette(SourceHighlight);
finalization
  CodeHighlighter.Free;
end.
