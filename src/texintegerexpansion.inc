{ SPDX-License-Identifier: GPL-3.0-or-later }
  function ReadInteger(out Value:Integer; Depth:Integer; InternalOnly,InExpression:Boolean):Boolean; forward;
  procedure Unread(const Item:TToken);
  begin Input[Count-1].Position:=Item.Start; end;
  function NumberToken(out Item:TToken; Depth:Integer; SkipSpaces:Boolean):Boolean;
  var Name:string;
  begin
    while Next(Item) do begin
      if (Item.Text=' ') and SkipSpaces then Continue;
      if Item.Text[1]='\' then begin
        Name:=Copy(Item.Text,2,MaxInt);
        if (RegisterKey(Name)<>'') or (((Name='value') or (Name='count') or (Name='numexpr')) and
          UsesStandardDefinition(Find(Name))) then Exit(True);
      end;
      if not Expand(Item,Depth) then Exit(not Failed);
    end;
    Result:=False;
  end;
  function BoundedInteger(Number:Int64):Boolean;
  begin Result:=(Number>=-High(Integer)) and (Number<=High(Integer)); end;
  function ReadExpression(out Value:Integer; Depth:Integer):Boolean;
  var Operation:string; Term:Integer; Sum:Int64; Subtract:Boolean;
    function NextOperator:string;
    var Item:TToken;
    begin
      Result:=''; if not NumberToken(Item,Depth,True) then Exit;
      if (Length(Item.Text)=1) and (Item.Text[1] in ['+','-','*','/']) then Exit(Item.Text);
      Unread(Item);
    end;
    function ReadTerm(out Term:Integer):Boolean;
    var Factor,Divisor:Integer;
    begin
      Result:=False;
      if not ReadInteger(Term,Depth,False,True) then Exit;
      Operation:=NextOperator;
      while (Operation='*') or (Operation='/') do begin
        Factor:=1; Divisor:=1;
        if Operation='*' then begin
          if not ReadInteger(Factor,Depth,False,True) then Exit;
          Operation:=NextOperator;
        end;
        if Operation='/' then begin
          if not ReadInteger(Divisor,Depth,False,True) then Exit;
          Operation:=NextOperator;
        end;
        if not ScaleInteger(Term,Factor,Divisor,High(Integer),Term) then Exit;
      end;
      Result:=not Failed;
    end;
  begin
    Result:=False;
    if not ReadTerm(Term) then Exit;
    Sum:=Term;
    while Operation<>'' do begin
      Subtract:=Operation='-';
      if not ReadTerm(Term) then Exit;
      if Subtract then Sum:=Sum-Term else Sum:=Sum+Term;
      if not BoundedInteger(Sum) then Exit;
    end;
    Value:=Integer(Sum); Result:=True;
  end;
  function ReadInteger(out Value:Integer; Depth:Integer; InternalOnly,InExpression:Boolean):Boolean;
  var Item:TToken; Negative:Boolean; Base,Digit,Slot:Integer; Number:Int64; Key:string;
  begin
    Result:=False; Value:=0;
    if (Depth>=Length(Input)) or not NumberToken(Item,Depth,True) then Exit;
    Negative:=False;
    while not InternalOnly and ((Item.Text='+') or (Item.Text='-')) do begin
      if Item.Text='-' then Negative:=not Negative;
      if not NumberToken(Item,Depth,True) then Exit;
    end;
    case Item.Text of
      '\numexpr':begin
        if not ReadExpression(Value,Depth+1) then Exit;
        if NumberToken(Item,Depth,True) then if Item.Text<>'\relax' then Unread(Item);
      end;
      '(':begin
        if not InExpression or not ReadExpression(Value,Depth+1) then Exit;
        if not NumberToken(Item,Depth,True) or (Item.Text<>')') then Exit;
      end;
      '\value':if not IntegerValue('c@'+Trim(Argument(True)),Value) then Exit;
      '\count':begin
        if not ReadInteger(Slot,Depth+1,False,False) or (Slot<0) or (Slot>32767) then Exit;
        if not IntegerValue('#'+IntToStr(Slot),Value) then Exit;
      end;
      else begin
        Key:=''; if Item.Text[1]='\' then Key:=RegisterKey(Copy(Item.Text,2,MaxInt));
        if Key<>'' then begin
          if not RegisterValue(Key,Value) then Exit;
        end else begin
          if InternalOnly then Exit;
          Base:=10;
          if (Item.Text='"') or (Item.Text='''') then begin
            if Item.Text='"' then Base:=16 else Base:=8;
            if not NumberToken(Item,Depth,False) then Exit;
          end;
          Number:=0; Slot:=0;
          repeat
            Digit:=-1;
            if Length(Item.Text)=1 then case Item.Text[1] of
              '0'..'9':Digit:=Ord(Item.Text[1])-Ord('0');
              'A'..'F':Digit:=Ord(Item.Text[1])-Ord('A')+10;
            end;
            if (Digit<0) or (Digit>=Base) then begin
              if Item.Text<>' ' then Unread(Item);
              Break;
            end;
            Number:=Number*Base+Digit; Inc(Slot);
            if not BoundedInteger(Number) then Exit;
          until not NumberToken(Item,Depth,False);
          if Slot=0 then Exit;
          Value:=Integer(Number);
        end;
      end;
    end;
    if Negative then Value:=-Value;
    Result:=not Failed;
  end;
