{ SPDX-License-Identifier: GPL-3.0-or-later }
function TParagraphDraft.VerbatimBox(Node:TMathNode; Size:Integer; out LastBaseline:Integer):TDraftBox;
var Field,Symbol:TMathNode; Saved,CodeStyle:TTeXTextStyle; FontName,NumberStyle,C,Columns,ColumnAlign,Frame:string;
    FontStyle:TFontStyles; Options:TStringList; Tokens:TListingTokens;
    TokenStyles:array[TListingKind] of string; Kind,LastKind:TListingKind;
    OldHeight,P,First,X,Y,LineHeight,LineBaseline,Count,TokenIndex,LineNumber,LeftPadding,TabSize,Step,NumberSep,NumberWidth,ContentWidth,I,LineCount:Integer;
    Piece,Cell,Row:TDraftBox; BaseColor,OldColor:TColor; NumberPending,Listing,FixedColumns,BreakLines,ShowNumbers,NeedStyle:Boolean;
    Em,Points,RowStep,NextY:Double; CellWidth,RunLimit,FramePadding,TopInset,BottomInset:Integer;
  procedure StartRow;
  begin
    X:=LeftPadding; Y:=Round(NextY); NextY:=NextY+RowStep;
    LineHeight:=Round(NextY)-Y;
  end;
  procedure TokenStyle(const Source:string);
  var Q:Integer; Cmd:string;
  begin
    ApplyTextStyle(FTextStyle,Source,Directory); Q:=1;
    while Q<=Length(Source) do begin
      if Source[Q]<>'\' then begin Inc(Q); Continue; end;
      Cmd:=ReadTeXCommand(Source,Q); if Cmd='color' then FDefaultColor:=DocumentColor(ReadTeXGroup(Source,Q,'{','}'),'',HeadingContext);
    end;
    FDefaultFont:='Latin Modern Roman';
    if FTextStyle.Family=FTextStyle.Mono then FDefaultFont:='Latin Modern Mono'
    else if FTextStyle.Family=FTextStyle.Sans then FDefaultFont:='Latin Modern Sans';
  end;
  function Dimension(const Key,Default:string):Integer;
  var Value:string;
  begin
    Value:=Options.Values[Key]; if Value='' then Value:=Default;
    Result:=DraftDimension(Value,Em,FMathWidth,0,Points);
  end;
  function CharacterBox:TDraftBox;
  var Command:string;
  begin
    Command:='';
    if FTextStyle.Family<>FTextStyle.Mono then case C of
      '\':Command:='textbackslash'; '{','}':Command:=C; '|':Command:='textbar';
      '_':Command:='textunderscore'; '^':Command:='textasciicircum'; '~':Command:='textasciitilde';
      '<':Command:='textless'; '>':Command:='textgreater';
    end;
    if Command='' then Exit(Leaf(C,Field.ID,Size,First));
    Symbol:=TMathNode.Create(mkCommand,'\'+Command);
    try Symbol.ID:=Field.ID; Result:=TextSymbolBox(Symbol,Size); finally Symbol.Free; end;
    Result.FirstChar:=First; Result.CharCount:=1; SetLength(Result.Stops,2); Result.Stops[1]:=Result.W;
  end;
  function ColumnOffset(Width:Integer):Integer;
  begin
    if ColumnAlign='r' then Result:=CellWidth-Width
    else if ColumnAlign='l' then Result:=0 else Result:=(CellWidth-Width) div 2;
  end;
  function TextPiece:TDraftBox;
  const Letters=['A'..'Z','a'..'z','0'..'9'];
  var Limit,J,Delta:Integer;
  begin
    { One shaped run can serve the whole identifier, including all caret stops.
      Keep special characters and ligatures on the literal character path. }
    Count:=1;
    if (P>=RunLimit) and ((Field.Text[P] in Letters) or (FixedColumns and (Field.Text[P]=' '))) and
      (FixedColumns or (not BreakLines and (FTextStyle.Family=FTextStyle.Mono))) then begin
      Limit:=Min(Length(Field.Text)+1,P+256);
      if TokenIndex<Length(Tokens) then Limit:=Min(Limit,Tokens[TokenIndex].Finish);
      if BreakLines then Limit:=Min(Limit,P+Max(1,(FMathWidth-4-X) div CellWidth));
      if Field.Text[P]=' ' then
        while (P+Count<Limit) and (Field.Text[P+Count]=' ') do Inc(Count)
      else while (P+Count<Limit) and (Field.Text[P+Count] in Letters) do Inc(Count);
      if Count>1 then begin
        C:=Copy(Field.Text,P,Count); Result:=Leaf(C,Field.ID,Size,First);
        if Result.TextRun.Valid and (Length(Result.TextRun.Glyphs)=Count) and
          (Length(Result.Stops)=Count+1) and (Result.TextEm>0) then begin
          if FixedColumns then begin
            for J:=0 to Count-1 do begin
              Delta:=ColumnOffset(Round(Result.TextRun.Glyphs[J].Advance*Result.TextEm));
              Result.TextRun.Glyphs[J].X:=(J*CellWidth+Delta)/Result.TextEm;
              Result.Stops[J+1]:=(J+1)*CellWidth;
            end;
            Result.W:=Count*CellWidth; Result.TextRun.Width:=Result.W/Result.TextEm;
          end;
          Exit;
        end;
        Result.Free; RunLimit:=P+Count; Count:=1;
      end;
    end;
    C:=Copy(Field.Text,P,Max(1,UTF8CodepointSize(PChar(Field.Text)+P-1)));
    Result:=CharacterBox;
  end;
  procedure PlacePiece;
  begin
    if PageLayout and ((Row=nil) or (Y>=Row.Y+Row.H)) then begin
      Row:=TDraftBox.Create; Row.Y:=Y; Row.H:=LineHeight; Row.Baseline:=LineBaseline;
      Row.StartsPageLine:=Result.Children.Count>0;
      if not Row.StartsPageLine and (TopInset>0) then begin
        { The first box on the page is the top rule, before the text strut. }
        Row.Y:=0; Inc(Row.H,TopInset); Row.Baseline:=FramePadding;
      end;
      Result.Children.Add(Row);
    end;
    Dec(Piece.Y,Row.Y); Row.Children.Add(Piece);
  end;
  procedure Line(X1,Y1,X2,Y2:Integer);
  var N:Integer;
  begin
    N:=Length(Result.Lines); SetLength(Result.Lines,N+1);
    Result.Lines[N].A:=Point(X1,Y1); Result.Lines[N].B:=Point(X2,Y2); Result.Lines[N].Width:=Max(1,Dimension('framerule','0.4pt'));
  end;
begin
  LastBaseline:=0; Result:=TDraftBox.Create; if Node.Children.Count=0 then Exit;
  if PageLayout then Row:=nil else Row:=Result;
  Field:=TMathNode(Node.Children[0]); Saved:=FTextStyle; FontName:=FDefaultFont;
  FontStyle:=FDefaultStyle; OldHeight:=FDefaultHeight; OldColor:=FDefaultColor; Options:=TStringList.Create;
  try
    Listing:=Node.Text='lstlisting'; Tokens:=nil; TokenIndex:=0; LeftPadding:=0; LineNumber:=1; NumberPending:=True;
    FDefaultStyle:=[]; FDefaultHeight:=0;
    if Listing then begin
      ListingOptions(HeadingContext,Node.Prefix,Options); TokenStyle(Options.Values['basicstyle']);
      Tokens:=ListingTokens(Field.Text,Options,HeadingContext,Directory);
      LineNumber:=StrToIntDef(Options.Values['firstnumber'],1);
    end else begin
      FTextStyle.Family:=FTextStyle.Mono; FTextStyle.Series:='m'; FTextStyle.Shape:='n'; TokenStyle('');
    end;
    BaseColor:=FDefaultColor; CodeStyle:=FTextStyle; Em:=FPointPixels*CodeStyle.Points;
    Points:=FPointPixels; Step:=Max(1,StrToIntDef(Options.Values['stepnumber'],1));
    Columns:=Options.Values['columns']; P:=1; ColumnAlign:=ReadTeXGroup(Columns,P,'[',']'); Columns:=Copy(Columns,P,MaxInt);
    FixedColumns:=Listing and (Columns='fixed'); C:=Options.Values['basewidth']; P:=Pos(',',C); if P>0 then C:=Copy(C,1,P-1);
    CellWidth:=Max(1,DraftDimension(C,Em,FMathWidth,Round(Em*0.6),Points));
    TabSize:=EnsureRange(StrToIntDef(Options.Values['tabsize'],8),1,32);
    BreakLines:=Options.Values['breaklines']='true';
    TokenStyles[lkPlain]:=Options.Values['identifierstyle']; TokenStyles[lkKeyword]:=Options.Values['keywordstyle'];
    TokenStyles[lkComment]:=Options.Values['commentstyle']; TokenStyles[lkString]:=Options.Values['stringstyle'];
    NumberSep:=Dimension('numbersep','10pt'); NumberWidth:=0; NumberStyle:=Options.Values['numberstyle'];
    ShowNumbers:=(Options.Values['numbers']='left') or (Options.Values['numbers']='right');
    if ShowNumbers then begin
      TokenStyle(NumberStyle); LineCount:=0;
      for I:=2 to Length(Field.Text)-1 do if (Field.Text[I]=#10) and ((I<>2) or (Field.Text[1]<>#13)) then Inc(LineCount);
      Piece:=Leaf(IntToStr(Int64(LineNumber)+LineCount),-1,Size,0); NumberWidth:=Piece.W; Piece.Free;
      if Options.Values['numbers']='left' then LeftPadding:=NumberWidth+NumberSep;
      FTextStyle:=CodeStyle; FDefaultColor:=BaseColor; TokenStyle('');
    end;
    RowStep:=CodeStyle.Baseline*CodeStyle.Spread*Points;
    if RowStep<1.5 then RowStep:=Max(1,Em*1.2);
    Piece:=Leaf('M',-1,Size,0); LineBaseline:=Piece.Baseline; Piece.Free;
    TopInset:=0; BottomInset:=0; FramePadding:=0;
    if Listing then begin
      Frame:=Options.Values['frame'];
      case Frame of
        'none':Frame:='';
        'leftline':Frame:='l';
        'topline':Frame:='t';
        'bottomline':Frame:='b';
        'lines':Frame:='tb';
        'single','shadowbox':Frame:='trbl';
        else Frame:=LowerCase(Frame);
      end;
      if Frame<>'' then begin
        FramePadding:=Max(1,Dimension('framesep','3pt')+Dimension('framerule','0.4pt'));
        if Pos('t',Frame)>0 then TopInset:=Max(0,FramePadding+Dimension('framextopmargin','0pt'));
        if Pos('b',Frame)>0 then BottomInset:=Max(0,FramePadding+Dimension('framexbottommargin','0pt'));
      end;
    end;
    P:=1; First:=0; NextY:=TopInset; StartRow; ContentWidth:=0; NeedStyle:=True; LastKind:=lkPlain; RunLimit:=1;
    while P<=Length(Field.Text) do begin
      if Field.Text[P] in [#10,#13] then begin
        Count:=1;
        if (Field.Text[P]=#13) and (P<Length(Field.Text)) and (Field.Text[P+1]=#10) then Inc(Count);
        Piece:=Leaf('',Field.ID,Size,First); Piece.CharCount:=Count; SetLength(Piece.Stops,Count+1);
        Piece.X:=X; Piece.Y:=Y; PlacePiece;
        if (P>1) and (P+Count<=Length(Field.Text)) then begin StartRow; Inc(LineNumber); NumberPending:=True; end;
        Inc(P,Count);
      end else begin
        if NumberPending then begin
          if ShowNumbers and ((LineNumber mod Step)=0) then begin
            FTextStyle:=CodeStyle; FDefaultColor:=BaseColor; TokenStyle(NumberStyle);
            Piece:=Leaf(IntToStr(LineNumber),-1,Size,0); Piece.Y:=Y+LineBaseline-Piece.Baseline;
            if LeftPadding>0 then Piece.X:=LeftPadding-NumberSep-Piece.W else Piece.X:=Max(40,FMathWidth)+NumberSep;
            PlacePiece; NeedStyle:=True;
          end;
          NumberPending:=False;
        end;
        while (TokenIndex<High(Tokens)) and (P>=Tokens[TokenIndex].Finish) do Inc(TokenIndex);
        Kind:=lkPlain; if TokenIndex<Length(Tokens) then Kind:=Tokens[TokenIndex].Kind;
        if NeedStyle or (Kind<>LastKind) then begin
          FTextStyle:=CodeStyle; FDefaultColor:=BaseColor; TokenStyle(TokenStyles[Kind]);
          LastKind:=Kind; NeedStyle:=False;
        end;
        Piece:=TextPiece;
        if FixedColumns and (C=' ') then begin
          Piece.W:=CellWidth; SetLength(Piece.Stops,2); Piece.Stops[1]:=CellWidth;
        end else if FixedColumns and (Count=1) and (C<>#9) then begin
          Cell:=TDraftBox.Create; Cell.ID:=Field.ID; Cell.FirstChar:=First; Cell.CharCount:=1;
          Cell.W:=CellWidth; Cell.H:=Piece.H; Cell.Baseline:=Piece.Baseline;
          SetLength(Cell.Stops,2); Cell.Stops[1]:=Cell.W; Piece.ID:=-1;
          Piece.X:=ColumnOffset(Piece.W);
          Cell.Children.Add(Piece); Piece:=Cell;
        end;
        if C=#9 then begin
          Piece.Text:=''; Piece.W:=(TabSize-((X-LeftPadding) div CellWidth) mod TabSize)*CellWidth;
          Piece.CharCount:=1; SetLength(Piece.Stops,2); Piece.Stops[1]:=Piece.W;
        end;
        if BreakLines and (X+Piece.W>FMathWidth-4) and (X>LeftPadding) then begin
          StartRow;
          if C=#9 then begin Piece.W:=TabSize*CellWidth; Piece.Stops[1]:=Piece.W; end;
        end;
        Piece.X:=X; Piece.Y:=Y+LineBaseline-Piece.Baseline;
        if (C=' ') and (Node.Text='verbatim*') then Piece.Shape:=18;
        PlacePiece; Inc(X,Piece.W); ContentWidth:=Max(ContentWidth,X);
        Inc(P,Length(C));
      end;
      Inc(First,Count);
    end;
    Piece:=Leaf('',Field.ID,Size,First); Piece.X:=X; Piece.Y:=Y; PlacePiece;
    LastBaseline:=Y+LineBaseline;
    Result.W:=Max(12,ContentWidth); Result.H:=Y+Max(LineHeight,LineBaseline)+BottomInset;
    Result.Baseline:=TopInset+LineBaseline;
    if Listing then begin
      Result.Shape:=9; Result.Color:=BaseColor;
      if Frame<>'' then begin
        C:=Options.Values['rulecolor']; if C<>'' then begin FDefaultColor:=BaseColor; TokenStyle(C); Result.Color:=FDefaultColor; end;
        if Pos('t',Frame)>0 then Line(LeftPadding,0,Max(ContentWidth,FMathWidth),0);
        if Pos('b',Frame)>0 then Line(LeftPadding,Result.H,Max(ContentWidth,FMathWidth),Result.H);
        if Pos('l',Frame)>0 then Line(LeftPadding,0,LeftPadding,Result.H);
        if Pos('r',Frame)>0 then Line(Max(ContentWidth,FMathWidth),0,Max(ContentWidth,FMathWidth),Result.H);
        Result.W:=Max(Result.W,FMathWidth);
      end;
      if Options.Values['backgroundcolor']<>'' then begin
        FDefaultColor:=clWhite; TokenStyle(Options.Values['backgroundcolor']); Result.FillColor:=FDefaultColor; Result.W:=Max(Result.W,FMathWidth);
      end;
      if Options.Values['numbers']='right' then Result.W:=Max(Result.W,FMathWidth+NumberSep+NumberWidth);
    end;
  finally Options.Free; FTextStyle:=Saved; FDefaultColor:=OldColor; FDefaultFont:=FontName; FDefaultStyle:=FontStyle; FDefaultHeight:=OldHeight; end;
end;

type TSourceRow=class(TDraftBox)
  First,Last:Boolean;
end;

procedure TParagraphDraft.AppendListing(Box:TDraftBox);
var I,J,N:Integer; Row,Part:TDraftBox;
begin
  if not PageLayout or (Box.Children.Count<=1) then begin FRoot.Children.Add(Box); Exit; end;
  { Vertical rules and the fill follow the page shifts of individual lines.
    Horizontal rules stay on the first and last rows of the listing. }
  try
    for I:=0 to Box.Children.Count-1 do begin
      if Box.CodeBackground then begin
        Row:=TSourceRow.Create; FRoot.Children.Add(Row); Row.CodeBackground:=True;
        TSourceRow(Row).First:=I=0; TSourceRow(Row).Last:=I=Box.Children.Count-1;
        Part:=TDraftBox(Box.Children.Transfer(I,Row.Children));
        if I>0 then Row.Y:=Part.Y-1;
        Dec(Part.Y,Row.Y); Row.H:=Part.Y+Part.H+1; Row.Baseline:=Part.Y+Part.Baseline;
      end else Row:=TDraftBox(Box.Children.Transfer(I,FRoot.Children));
      Row.X:=Box.X; Row.W:=Box.W; Row.Shape:=Box.Shape; Row.FillColor:=Box.FillColor; Row.Color:=Box.Color;
      if I=Box.Children.Count-1 then Row.H:=Box.H-Row.Y;
      for J:=0 to High(Box.Lines) do with Box.Lines[J] do begin
        if (B.Y<Row.Y) or (A.Y>Row.Y+Row.H) then Continue;
        N:=Length(Row.Lines); SetLength(Row.Lines,N+1); Row.Lines[N]:=Box.Lines[J];
        Row.Lines[N].A.Y:=Max(0,A.Y-Row.Y); Row.Lines[N].B.Y:=Min(Row.H,B.Y-Row.Y);
      end;
      Inc(Row.Y,Box.Y);
    end;
  finally Box.Free; end;
end;
