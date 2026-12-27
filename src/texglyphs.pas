unit TeXGlyphs;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses Types, Graphics, NativeTeXGlyphs, TeXFontData;
var TeXGlyphMetrics:array of TNativeTeXGlyph;
procedure RetainTeXGlyph(Index:Integer); inline;
procedure ReleaseTeXGlyph(Index:Integer); inline;
procedure TrimTeXGlyphs;
function ChooseTeXGlyph(const Kind:string; Height:Double=0; Size:PTeXMathSize=nil):Integer;
function IsNativeTeXGlyph(Index:Integer):Boolean;
function DrawTeXGlyph(Canvas:TCanvas; Index:Integer; const Bounds:TRect; Color:TColor=clDefault; PixelsPerEm:Double=0; WidthScale:Double=1):Boolean;
function TeXGlyphLeft(Index:Integer):Double;
function TeXGlyphInkBounds(Index,OriginX,Baseline:Integer; PixelsPerEm:Double; WidthScale:Double=1):TRect;
function TeXGlyphCacheCount:Integer;
procedure ClearTeXGlyphCache;
implementation
uses Math;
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
  TrimNativeTeXFaces;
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
function ChooseTeXGlyph(const Kind:string; Height:Double; Size:PTeXMathSize):Integer;
var I,B,Slot:Integer; Key:Int64; Hash:LongWord; Glyph,Existing:TNativeTeXGlyph;
begin
  if Kind='' then Exit(-1);
  Key:=0; if Size<>nil then Key:=Size^.Key;
  Height:=Ceil(Max(0,Height)*1024)/1024;
  Hash:=GlyphHash(Kind); B:=Hash and High(Buckets);
  Slot:=(Hash xor Trunc(Height*1024) xor Key) and High(Recent);
  if (Recent[Slot].Kind=Kind) and (Recent[Slot].Height=Height) and (Recent[Slot].SizeKey=Key) then Exit(Recent[Slot].Index);
  I:=Buckets[B];
  if Height=0 then while I<>0 do begin
    Existing:=TeXGlyphMetrics[I-1];
    if Existing.NaturalSize and (Existing.SizeKey=Key) and (Existing.Kind=Kind) then Exit(I-1);
    I:=Existing.Next;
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
    if Result<0 then begin
      if FreeCount>0 then begin Dec(FreeCount); Result:=FreeSlots[FreeCount]; end
      else begin Result:=Length(TeXGlyphMetrics); SetLength(TeXGlyphMetrics,Result+1); end;
      Glyph.Kind:=Kind; Glyph.SizeKey:=Key; Glyph.Next:=Buckets[B]; Buckets[B]:=Result+1;
      TeXGlyphMetrics[Result]:=Glyph; Changed:=True;
    end;
    if Height=0 then begin TeXGlyphMetrics[Result].NaturalSize:=True; Exit; end;
  end;
  Recent[Slot].Kind:=Kind; Recent[Slot].Height:=Height; Recent[Slot].Index:=Result; Recent[Slot].SizeKey:=Key;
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
