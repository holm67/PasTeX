unit TeXTextMetrics;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses Types, Graphics;
function TeXTextExtent(Canvas:TCanvas; const Text:string):TSize;
function TeXTextWidth(Canvas:TCanvas; const Text:string):Integer;
procedure SourceTextStops(Canvas:TCanvas; const Text:string; Width:Integer; var Stops:array of Integer);
{$IFDEF LCLwin32}
type TMathGlyphIndices=array of Word;
function MeasureMathRun(Canvas:TCanvas; const Text:string; out Glyphs:TMathGlyphIndices;
  var Stops:array of Integer; out Width,Height,Baseline:Integer):Boolean;
function DrawWidgetRun(Canvas:TCanvas; X,Top:Integer; const Glyphs:TMathGlyphIndices;
  const Text:string; const Stops:array of Integer):Boolean;
{$ENDIF}
implementation
uses Math, LazUTF8
  {$IFDEF LCLgtk2}, Gtk2Def, Pango{$ENDIF}
  {$IFDEF LCLgtk3}, Gtk3Objects, LazPango1{$ENDIF}
  {$IFDEF LCLwin32}, Windows, TeXUnicode{$ENDIF}
  {$IFDEF LCLqt5}, QtObjects, Qt5{$ENDIF}{$IFDEF LCLqt6}, QtObjects, Qt6{$ENDIF};
{$IFDEF LCLwin32}
type TMathRange=packed record First,Last,StartGlyph:LongWord; end;
var MathRanges:array of TMathRange;

{ GDI can measure a surrogate pair as two missing characters and draw no ink.
  Read the selected math face's Unicode cmap once for all optical sizes. }
function LoadMathRanges(DC:HDC):Boolean;
const CMap=$70616D63;
var Data:array of Byte; Size,Offset,Count:LongWord; I,J:Integer;
  function U16(P:Integer):Word;
  begin Result:=BEtoN(PWord(@Data[P])^); end;
  function U32(P:Integer):LongWord;
  begin Result:=BEtoN(PLongWord(@Data[P])^); end;
begin
  Result:=False;
  Size:=GetFontData(DC,CMap,0,nil,0);
  if (Size<16) or (Size>1024*1024) then Exit;
  SetLength(Data,Size);
  if GetFontData(DC,CMap,0,@Data[0],Size)<>Size then Exit;
  if U16(2)>(Size-4) div 8 then Exit;
  for I:=0 to Integer(U16(2))-1 do begin
    Offset:=U32(8+I*8);
    if (Offset>Size-16) or (U16(Offset)<>12) then Continue;
    Count:=U32(Offset+12);
    if (Count=0) or (Count>(Size-Offset-16) div 12) then Continue;
    Inc(Offset,16); SetLength(MathRanges,Count);
    for J:=0 to Integer(Count)-1 do with MathRanges[J] do begin
      First:=U32(Offset); Last:=U32(Offset+4); StartGlyph:=U32(Offset+8);
      Inc(Offset,12);
    end;
    Exit(True);
  end;
end;

function MathGlyphIndex(Code:LongWord):Word;
var Lo,Hi,Mid:Integer;
begin
  Result:=0; Lo:=0; Hi:=High(MathRanges);
  while Lo<=Hi do begin
    Mid:=(Lo+Hi) div 2;
    with MathRanges[Mid] do
      if Code<First then Hi:=Mid-1
      else if Code>Last then Lo:=Mid+1
      else begin
        if QWord(StartGlyph)+Code-First<=High(Word) then Result:=StartGlyph+(Code-First);
        Exit;
      end;
  end;
end;

function MeasureMathRun(Canvas:TCanvas; const Text:string; out Glyphs:TMathGlyphIndices;
  var Stops:array of Integer; out Width,Height,Baseline:Integer):Boolean;
const ByIndex=$80;
var DC:HDC; Transform:TMat2; Ink:TGlyphMetrics; I,P,Depth:Integer;
begin
  Result:=False; Glyphs:=nil;
  if Text='' then Exit;
  Canvas.TextExtent('M'); DC:=Canvas.Handle;
  if (Length(MathRanges)=0) and not LoadMathRanges(DC) then Exit;
  Transform:=Default(TMat2); Transform.eM11.Value:=1; Transform.eM22.Value:=1;
  Width:=0; Baseline:=0; Depth:=0; P:=1;
  SetLength(Glyphs,High(Stops));
  for I:=0 to High(Glyphs) do begin
    Glyphs[I]:=MathGlyphIndex(NextUTF8CodePoint(Text,P));
    if (Glyphs[I]=0) or (GetGlyphOutlineW(DC,Glyphs[I],GGO_METRICS or ByIndex,
      @Ink,0,nil,@Transform)=GDI_ERROR) then begin Glyphs:=nil; Exit; end;
    Inc(Width,Ink.gmCellIncX); Stops[I+1]:=Width;
    Baseline:=Max(Baseline,Ink.gmptGlyphOrigin.Y);
    Depth:=Max(Depth,Integer(Ink.gmBlackBoxY)-Ink.gmptGlyphOrigin.Y);
  end;
  Height:=Max(1,Baseline+Depth); Result:=True;
end;

function DrawWidgetRun(Canvas:TCanvas; X,Top:Integer; const Glyphs:TMathGlyphIndices;
  const Text:string; const Stops:array of Integer):Boolean;
var DC:HDC; SavedColor:COLORREF; SavedMode,I,Count:Integer;
    Wide:UnicodeString; Advances:array of Integer;
begin
  Count:=Length(Glyphs);
  if Count=0 then begin
    { GDI rounds each glyph advance separately. Use the same cumulative
      positions as the caret so long literal runs retain their final space. }
    Count:=Length(Text);
    if (Count<2) or (Count>8192) or (High(Stops)<>Count) then Exit(False);
    Wide:=UTF8Decode(Text); if Length(Wide)<>Count then Exit(False);
    SetLength(Advances,Count);
    for I:=0 to Count-1 do Advances[I]:=Stops[I+1]-Stops[I];
  end;
  DC:=Canvas.Handle; SavedMode:=SetBkMode(DC,TRANSPARENT);
  SavedColor:=SetTextColor(DC,ColorToRGB(Canvas.Font.Color));
  try
    if Length(Glyphs)>0 then
      Result:=ExtTextOutW(DC,X,Top,ETO_GLYPH_INDEX,nil,PWideChar(@Glyphs[0]),Count,nil)
    else Result:=ExtTextOutW(DC,X,Top,0,nil,PWideChar(Wide),Count,@Advances[0]);
  finally
    SetTextColor(DC,SavedColor); SetBkMode(DC,SavedMode);
  end;
end;
{$ENDIF}
function TeXTextExtent(Canvas:TCanvas; const Text:string):TSize;
{$IF DEFINED(LCLqt5) OR DEFINED(LCLqt6)}
var Wide:WideString; I:Integer;
{$ENDIF}
begin
  { This selects the canvas font into its native device context as well. }
  Result:=Canvas.TextExtent(Text);
  {$IF DEFINED(LCLqt5) OR DEFINED(LCLqt6)}
  { Qt counts UTF-16 code units. Only four-byte UTF-8 characters need a
    second measurement to include both halves of a surrogate pair. }
  for I:=1 to Length(Text) do if Byte(Text[I]) in [$F0..$F4] then begin
    Wide:=UTF8Decode(Text);
    if Length(Wide)>0 then Result.cx:=TQtDeviceContext(Canvas.Handle).Metrics.width(@Wide,Length(Wide));
    Break;
  end;
  {$ENDIF}
end;
function TeXTextWidth(Canvas:TCanvas; const Text:string):Integer;
begin Result:=TeXTextExtent(Canvas,Text).cx; end;
{$IF DEFINED(LCLqt5) OR DEFINED(LCLqt6)}
function NativeSourceStops(Canvas:TCanvas; const Text:string; Width:Integer; var Stops:array of Integer):Boolean;
var Wide:WideString; Layout:QTextLayoutH; Line:QTextLineH; P,I:Integer;
begin
  Result:=False;
  Wide:=UTF8Decode(Text); if Wide='' then Exit;
  Canvas.TextExtent('M');
  Layout:=QTextLayout_Create(@Wide,TQtDeviceContext(Canvas.Handle).font.FHandle);
  Line:=QTextLine_Create;
  try
    QTextLayout_beginLayout(Layout); QTextLayout_createLine(Layout,Line);
    if QTextLine_isValid(Line) then QTextLine_setLineWidth(Line,Max(Width+256,1024));
    QTextLayout_endLayout(Layout);
    if not QTextLine_isValid(Line) or (QTextLine_textLength(Line)<>Length(Wide)) then Exit;
    { QTextLine positions count UTF-16 units. The editor indexes code points. }
    P:=0;
    for I:=1 to High(Stops) do begin
      if P=Length(Wide) then begin Stops[I]:=Width; Continue; end;
      Inc(P);
      if (Ord(Wide[P]) and $FC00=$D800) and (P<Length(Wide)) then Inc(P);
      Stops[I]:=Round(QTextLine_cursorToX(Line,P));
      if (Stops[I]<Stops[I-1]) or (Stops[I]>Width+1) then Exit;
      if P=Length(Wide) then begin
        if Abs(Stops[I]-Width)>1 then Exit;
        Stops[I]:=Width;
      end;
    end;
    Result:=P=Length(Wide);
  finally QTextLine_destroy(Line); QTextLayout_destroy(Layout); end;
end;
{$ENDIF}
{$IF DEFINED(LCLgtk2) OR DEFINED(LCLgtk3)}
function NativeSourceStops(Canvas:TCanvas; const Text:string; Width:Integer; var Stops:array of Integer):Boolean;
var Layout:PPangoLayout; Iter:PPangoLayoutIter; Area,Cluster:TPangoRectangle; I,Previous,Offset:Integer;
begin
  Result:=False;
  { TextExtent prepares the same Pango layout as TextOut. Walk it once in
    source order, falling back for lines with reordered characters. }
  Canvas.TextExtent(Text);
  {$IFDEF LCLgtk2}
  Layout:=TGtkDeviceContext(Canvas.Handle).GetFont^.GDIFontObject;
  {$ELSE}
  Layout:=TGtk3DeviceContext(Canvas.Handle).CurrentFont.Layout;
  {$ENDIF}
  if Layout=nil then Exit;
  Iter:=pango_layout_get_iter(Layout); if Iter=nil then Exit;
  try
    I:=0; Previous:=-1;
    repeat
      Offset:=pango_layout_iter_get_index(Iter);
      if (Offset<=Previous) or (I>=High(Stops)) then Exit;
      Previous:=Offset;
      Inc(I);
      pango_layout_iter_get_char_extents(Iter,@Area);
      pango_layout_iter_get_cluster_extents(Iter,nil,@Cluster);
      { The iterator divides a grapheme equally among its code points.
        Use actual cursor positions for combining marks and ligatures. }
      if Area.Width<>Cluster.Width then pango_layout_index_to_pos(Layout,Offset,@Area);
      Stops[I]:=(Int64(Area.x)+Area.Width+PANGO_SCALE div 2) div PANGO_SCALE;
      if (Stops[I]<Stops[I-1]) or (Stops[I]>Width) then Exit;
    until not pango_layout_iter_next_char(Iter);
    if (I<>UTF8Length(Text)) or (Abs(Stops[I]-Width)>1) then Exit;
    for Offset:=I to High(Stops) do Stops[Offset]:=Width;
    Result:=True;
  finally pango_layout_iter_free(Iter); end;
end;
{$ENDIF}
procedure SourceTextStops(Canvas:TCanvas; const Text:string; Width:Integer; var Stops:array of Integer);
var I,P:Integer;
begin
  {$IF DEFINED(LCLgtk2) OR DEFINED(LCLgtk3) OR DEFINED(LCLqt5) OR DEFINED(LCLqt6)}
  if (Length(Text)>=8) and (Pos(#9,Text)=0) and NativeSourceStops(Canvas,Text,Width,Stops) then Exit;
  {$ENDIF}
  P:=1;
  for I:=1 to High(Stops) do begin
    if P<=Length(Text) then Inc(P,Max(1,UTF8CodepointSize(PChar(Text)+P-1)));
    if P>Length(Text) then Stops[I]:=Width else Stops[I]:=TeXTextWidth(Canvas,Copy(Text,1,P-1));
  end;
end;
end.
