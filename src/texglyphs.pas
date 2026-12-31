unit TeXGlyphs;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses Classes, Types, Graphics, NativeTeXGlyphs, TeXFontData;
type
  TOutlineBatch=class
  private
    FReader:TThread;
    FKeys:TStringList;
  public
    destructor Destroy; override;
    function CollectReady:Boolean;
    function BeginMeasure:Boolean;
    function EndMeasure:Boolean;
  end;
var TeXGlyphMetrics:array of TNativeTeXGlyph;
procedure RetainTeXGlyph(Index:Integer); inline;
procedure ReleaseTeXGlyph(Index:Integer); inline;
procedure TrimTeXGlyphs;
function ChooseTeXGlyph(const Kind:string; Height:Double=0; Size:PTeXMathSize=nil):Integer;
function ReadyUnicodeGlyph(const Font:string; Code:Integer; out Index:Integer):Boolean;
function IsNativeTeXGlyph(Index:Integer):Boolean;
function DrawTeXGlyph(Canvas:TCanvas; Index:Integer; const Bounds:TRect; Color:TColor=clDefault; PixelsPerEm:Double=0; WidthScale:Double=1):Boolean;
function TeXGlyphLeft(Index:Integer):Double;
function TeXGlyphInkBounds(Index,OriginX,Baseline:Integer; PixelsPerEm:Double; WidthScale:Double=1):TRect;
function TeXGlyphCacheCount:Integer;
procedure ClearTeXGlyphCache;
implementation
uses Math, SysUtils, OpenTypeShaping;
const PlanLimit=4096;
var Buckets:array[0..4095] of Integer;
    Recent:array[0..2047] of record Kind:string; Height:Double; Index:Integer; SizeKey:Int64; end;
    FreeSlots:array of Integer;
    FreeCount:Integer;
    Changed:Boolean;
function GlyphHash(const Kind:string):LongWord;
var I:Integer;
begin
  {$push}{$Q-}{$R-}
  Result:=2166136261;
  for I:=1 to Length(Kind) do Result:=(Result xor Byte(Kind[I]))*16777619;
  {$pop}
end;
procedure RetainTeXGlyph(Index:Integer);
begin if Index>=0 then Inc(TeXGlyphMetrics[Index].References); end;
procedure ReleaseTeXGlyph(Index:Integer);
begin
  if Index<0 then Exit;
  Dec(TeXGlyphMetrics[Index].References);
  if TeXGlyphMetrics[Index].References=0 then Changed:=True;
end;
procedure TrimTeXGlyphs;
var I,B:Integer; G:TNativeTeXGlyph;
begin
  TrimNativeTeXFaces; TrimOpenTypeFaces;
  if not Changed or (Length(TeXGlyphMetrics)-FreeCount<=PlanLimit) then Exit;
  { Only recycle unreferenced outlines between layout passes. Retained
    paragraphs keep their indices even across very large alphabets. }
  Changed:=False; FreeCount:=0;
  SetLength(FreeSlots,Length(TeXGlyphMetrics));
  FillChar(Buckets,SizeOf(Buckets),0);
  for I:=0 to High(Recent) do Recent[I].Kind:='';
  for I:=0 to High(TeXGlyphMetrics) do begin
    G:=TeXGlyphMetrics[I];
    if (G=nil) or (G.References=0) then begin
      G.Free; TeXGlyphMetrics[I]:=nil; FreeSlots[FreeCount]:=I; Inc(FreeCount);
    end else begin
      B:=GlyphHash(G.Kind) and High(Buckets); G.Next:=Buckets[B]; Buckets[B]:=I+1;
    end;
  end;
end;
function SameParts(A,B:TNativeTeXGlyph):Boolean;
var I:Integer;
begin
  Result:=False;
  if (A=nil) or (A.Advance<>B.Advance) or (Length(A.Parts)<>Length(B.Parts)) then Exit;
  for I:=0 to High(A.Parts) do
    if (A.Parts[I].Font<>B.Parts[I].Font) or (A.Parts[I].Code<>B.Parts[I].Code) or
       (A.Parts[I].X<>B.Parts[I].X) or (A.Parts[I].Y<>B.Parts[I].Y) then Exit;
  Result:=True;
end;
threadvar PendingOutlines:TStringList;
function FindNaturalGlyph(const Kind:string; Key:Int64; B:Integer):Integer;
var I:Integer; G:TNativeTeXGlyph;
begin
  I:=Buckets[B];
  while I<>0 do begin
    G:=TeXGlyphMetrics[I-1];
    if G.NaturalSize and (G.SizeKey=Key) and (G.Kind=Kind) then Exit(I-1);
    I:=G.Next;
  end;
  Result:=-1;
end;
function KeepGlyph(Glyph:TNativeTeXGlyph; const Kind:string; Key:Int64; B:Integer):Integer;
begin
  if FreeCount>0 then begin Dec(FreeCount); Result:=FreeSlots[FreeCount]; end
  else begin Result:=Length(TeXGlyphMetrics); SetLength(TeXGlyphMetrics,Result+1); end;
  Glyph.Kind:=Kind; Glyph.SizeKey:=Key; Glyph.Next:=Buckets[B]; Buckets[B]:=Result+1;
  TeXGlyphMetrics[Result]:=Glyph; Changed:=True;
end;
function ChooseTeXGlyph(const Kind:string; Height:Double; Size:PTeXMathSize):Integer;
var I,B,Slot:Integer; Key:Int64; Hash:LongWord; Glyph,Existing:TNativeTeXGlyph;
begin
  if Kind='' then Exit(-1);
  Key:=0; if Size<>nil then Key:=Size^.Key;
  Height:=Ceil(Max(0,Height)*1024)/1024;
  Hash:=GlyphHash(Kind); B:=Hash and High(Buckets);
  Slot:=(Hash xor Trunc(Height*1024) xor Key) and High(Recent);
  if (Recent[Slot].Kind=Kind) and (Recent[Slot].Height=Height) and (Recent[Slot].SizeKey=Key) then Exit(Recent[Slot].Index);
  if Height=0 then begin
    Result:=FindNaturalGlyph(Kind,Key,B);
    if Result>=0 then Exit;
  end;
  Result:=-1;
  Glyph:=CreateNativeTeXGlyph(Kind,Height,Size);
  if Glyph<>nil then begin
    { Different delimiter heights often select the same font recipe. }
    I:=Buckets[B];
    while I<>0 do begin
      Existing:=TeXGlyphMetrics[I-1];
      if (Existing.SizeKey=Key) and (Existing.Kind=Kind) and SameParts(Existing,Glyph) then begin
        Result:=I-1; Glyph.Free; Break;
      end;
      I:=Existing.Next;
    end;
    if Result<0 then Result:=KeepGlyph(Glyph,Kind,Key,B);
    if Height=0 then begin TeXGlyphMetrics[Result].NaturalSize:=True; Exit; end;
  end;
  Recent[Slot].Kind:=Kind; Recent[Slot].Height:=Height; Recent[Slot].Index:=Result; Recent[Slot].SizeKey:=Key;
end;
function ReadyUnicodeGlyph(const Font:string; Code:Integer; out Index:Integer):Boolean;
var Kind:string;
begin
  Kind:='unicode-'+Font+'-'+IntToStr(Code);
  if PendingOutlines=nil then begin Index:=ChooseTeXGlyph(Kind); Exit(True); end;
  Index:=FindNaturalGlyph(Kind,0,GlyphHash(Kind) and High(Buckets));
  Result:=Index>=0;
  if not Result and (PendingOutlines.Count<512) then PendingOutlines.Add(Kind);
end;
destructor TOutlineBatch.Destroy;
begin
  if FReader<>nil then begin FReader.Terminate; FReader.Free; end;
  { Unclaimed results belong to the batch, including a cancelled read. }
  if FKeys<>nil then FKeys.OwnsObjects:=True;
  FKeys.Free;
  inherited Destroy;
end;
function TOutlineBatch.CollectReady:Boolean;
var I,B:Integer; G:TNativeTeXGlyph;
begin
  if FReader=nil then Exit(True);
  if not FReader.Finished then Exit(False);
  FreeAndNil(FReader);
  for I:=0 to FKeys.Count-1 do begin
    G:=TNativeTeXGlyph(FKeys.Objects[I]); if G=nil then Continue;
    B:=GlyphHash(FKeys[I]) and High(Buckets);
    if FindNaturalGlyph(FKeys[I],0,B)>=0 then G.Free
    else begin G.NaturalSize:=True; KeepGlyph(G,FKeys[I],0,B); end;
    FKeys.Objects[I]:=nil;
  end;
  FKeys.Clear; Result:=True;
end;
function TOutlineBatch.BeginMeasure:Boolean;
begin
  Result:=(PendingOutlines=nil) and (FReader=nil) and NativeTeXFontsAvailable;
  if not Result then Exit;
  if FKeys=nil then begin
    FKeys:=TStringList.Create; FKeys.CaseSensitive:=True; FKeys.UseLocale:=False;
    FKeys.Sorted:=True; FKeys.Duplicates:=dupIgnore;
  end;
  PendingOutlines:=FKeys;
end;
function TOutlineBatch.EndMeasure:Boolean;
begin
  PendingOutlines:=nil;
  Result:=FKeys.Count=0;
  if not Result then begin
    FReader:=ReadUnicodeOutlines(FKeys);
    if FReader=nil then FKeys.Clear;
  end;
end;
function IsNativeTeXGlyph(Index:Integer):Boolean;
begin Result:=(Index>=0) and (Index<Length(TeXGlyphMetrics)) and (TeXGlyphMetrics[Index]<>nil); end;
function TeXGlyphLeft(Index:Integer):Double;
begin Result:=0; if IsNativeTeXGlyph(Index) then Result:=TeXGlyphMetrics[Index].Left; end;
function TeXGlyphInkBounds(Index,OriginX,Baseline:Integer; PixelsPerEm,WidthScale:Double):TRect;
var L:Double;
begin
  Result:=Rect(OriginX,Baseline,OriginX,Baseline);
  if not IsNativeTeXGlyph(Index) then Exit;
  L:=TeXGlyphMetrics[Index].Left;
  with TeXGlyphMetrics[Index] do Result:=Rect(OriginX+Floor(L*PixelsPerEm*WidthScale),
    Baseline-Ceil(Above*PixelsPerEm),OriginX+Ceil((L+Width)*PixelsPerEm*WidthScale),
    Baseline-Floor((Above-Height)*PixelsPerEm));
end;
function DrawTeXGlyph(Canvas:TCanvas; Index:Integer; const Bounds:TRect; Color:TColor; PixelsPerEm,WidthScale:Double):Boolean;
begin
  Result:=IsNativeTeXGlyph(Index);
  if Result then Result:=TeXGlyphMetrics[Index].Draw(Canvas,Bounds,Color,PixelsPerEm,WidthScale);
end;
function TeXGlyphCacheCount:Integer;
begin Result:=NativeTeXGlyphCacheCount; end;
procedure ClearTeXGlyphCache;
begin ClearNativeTeXGlyphCache; end;
var I:Integer;
finalization
  ClearTeXGlyphCache;
  for I:=0 to High(TeXGlyphMetrics) do TeXGlyphMetrics[I].Free;
end.
